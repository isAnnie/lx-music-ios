#import "LXCryptoModule.h"
#import <CommonCrypto/CommonCryptor.h>
#import <CommonCrypto/CommonDigest.h>
#import <Security/Security.h>

@implementation LXCryptoModule

RCT_EXPORT_MODULE(CryptoModule);

#pragma mark - ASN.1 DER Helpers (X.509 SPKI & PKCS#8 <-> PKCS#1)

static void appendDERLength(NSMutableData *buf, NSUInteger length) {
  if (length < 0x80) {
    uint8_t b = (uint8_t)length;
    [buf appendBytes:&b length:1];
  } else if (length <= 0xFF) {
    uint8_t b[2] = { 0x81, (uint8_t)length };
    [buf appendBytes:b length:2];
  } else if (length <= 0xFFFF) {
    uint8_t b[3] = { 0x82, (uint8_t)(length >> 8), (uint8_t)(length & 0xFF) };
    [buf appendBytes:b length:3];
  } else {
    uint8_t b[4] = { 0x83, (uint8_t)(length >> 16), (uint8_t)((length >> 8) & 0xFF), (uint8_t)(length & 0xFF) };
    [buf appendBytes:b length:4];
  }
}

static NSData *wrapPKCS1PublicKeyToX509(NSData *pkcs1) {
  static const uint8_t rsaOID[] = {
    0x30, 0x0d, 0x06, 0x09, 0x2a, 0x86, 0x48, 0x86,
    0xf7, 0x0d, 0x01, 0x01, 0x01, 0x05, 0x00
  };
  NSMutableData *bitString = [NSMutableData data];
  uint8_t tagBit = 0x03;
  [bitString appendBytes:&tagBit length:1];
  appendDERLength(bitString, pkcs1.length + 1);
  uint8_t unusedBits = 0x00;
  [bitString appendBytes:&unusedBits length:1];
  [bitString appendData:pkcs1];

  NSMutableData *seq = [NSMutableData data];
  uint8_t tagSeq = 0x30;
  [seq appendBytes:&tagSeq length:1];
  appendDERLength(seq, sizeof(rsaOID) + bitString.length);
  [seq appendBytes:rsaOID length:sizeof(rsaOID)];
  [seq appendData:bitString];
  return seq;
}

static NSData *wrapPKCS1PrivateKeyToPKCS8(NSData *pkcs1) {
  static const uint8_t version[] = { 0x02, 0x01, 0x00 };
  static const uint8_t rsaOID[] = {
    0x30, 0x0d, 0x06, 0x09, 0x2a, 0x86, 0x48, 0x86,
    0xf7, 0x0d, 0x01, 0x01, 0x01, 0x05, 0x00
  };
  NSMutableData *octetString = [NSMutableData data];
  uint8_t tagOctet = 0x04;
  [octetString appendBytes:&tagOctet length:1];
  appendDERLength(octetString, pkcs1.length);
  [octetString appendData:pkcs1];

  NSMutableData *seq = [NSMutableData data];
  uint8_t tagSeq = 0x30;
  [seq appendBytes:&tagSeq length:1];
  appendDERLength(seq, sizeof(version) + sizeof(rsaOID) + octetString.length);
  [seq appendBytes:version length:sizeof(version)];
  [seq appendBytes:rsaOID length:sizeof(rsaOID)];
  [seq appendData:octetString];
  return seq;
}

static BOOL readDERLength(const uint8_t *bytes, NSUInteger totalLen, NSUInteger *idx, NSUInteger *outLen) {
  if (*idx >= totalLen) return NO;
  uint8_t b = bytes[(*idx)++];
  if ((b & 0x80) == 0) {
    *outLen = b;
    return YES;
  }
  NSUInteger numBytes = b & 0x7F;
  if (numBytes == 0 || numBytes > 4 || *idx + numBytes > totalLen) return NO;
  NSUInteger len = 0;
  for (NSUInteger i = 0; i < numBytes; i++) {
    len = (len << 8) | bytes[(*idx)++];
  }
  *outLen = len;
  return YES;
}

static NSData *stripX509PublicKeyHeader(NSData *keyData) {
  const uint8_t *bytes = keyData.bytes;
  NSUInteger totalLen = keyData.length;
  NSUInteger idx = 0;
  if (totalLen < 20 || bytes[idx++] != 0x30) return keyData;
  NSUInteger seqLen = 0;
  if (!readDERLength(bytes, totalLen, &idx, &seqLen)) return keyData;
  // Check if next tag is SEQUENCE (AlgorithmIdentifier) -> X.509 SPKI
  if (idx >= totalLen || bytes[idx] != 0x30) return keyData;
  idx++;
  NSUInteger oidSeqLen = 0;
  if (!readDERLength(bytes, totalLen, &idx, &oidSeqLen)) return keyData;
  idx += oidSeqLen;
  if (idx >= totalLen || bytes[idx++] != 0x03) return keyData;
  NSUInteger bitLen = 0;
  if (!readDERLength(bytes, totalLen, &idx, &bitLen)) return keyData;
  if (idx >= totalLen || bytes[idx++] != 0x00) return keyData;
  if (idx + bitLen - 1 > totalLen) return keyData;
  return [NSData dataWithBytes:(bytes + idx) length:(bitLen - 1)];
}

static NSData *stripPKCS8PrivateKeyHeader(NSData *keyData) {
  const uint8_t *bytes = keyData.bytes;
  NSUInteger totalLen = keyData.length;
  NSUInteger idx = 0;
  if (totalLen < 30 || bytes[idx++] != 0x30) return keyData;
  NSUInteger seqLen = 0;
  if (!readDERLength(bytes, totalLen, &idx, &seqLen)) return keyData;
  // version INTEGER 0
  if (idx + 3 > totalLen || bytes[idx] != 0x02) return keyData;
  idx++;
  NSUInteger verLen = 0;
  if (!readDERLength(bytes, totalLen, &idx, &verLen)) return keyData;
  idx += verLen;
  // If next tag is SEQUENCE (AlgorithmIdentifier) -> PKCS#8
  if (idx >= totalLen || bytes[idx] != 0x30) return keyData;
  idx++;
  NSUInteger oidSeqLen = 0;
  if (!readDERLength(bytes, totalLen, &idx, &oidSeqLen)) return keyData;
  idx += oidSeqLen;
  if (idx >= totalLen || bytes[idx++] != 0x04) return keyData;
  NSUInteger octLen = 0;
  if (!readDERLength(bytes, totalLen, &idx, &octLen)) return keyData;
  if (idx + octLen > totalLen) return keyData;
  return [NSData dataWithBytes:(bytes + idx) length:octLen];
}

static NSData *decodeBase64Clean(NSString *str) {
  if (!str) return nil;
  NSString *cleaned = [[str stringByReplacingOccurrencesOfString:@"\n" withString:@""]
                       stringByReplacingOccurrencesOfString:@"\r" withString:@""];
  cleaned = [cleaned stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
  return [[NSData alloc] initWithBase64EncodedString:cleaned options:NSDataBase64DecodingIgnoreUnknownCharacters];
}

#pragma mark - RSA

static SecKeyAlgorithm rsaAlgorithmForPadding(NSString *padding) {
  if ([padding isEqualToString:@"RSA/ECB/NoPadding"]) {
    return kSecKeyAlgorithmRSAEncryptionRaw;
  }
  return kSecKeyAlgorithmRSAEncryptionOAEPSHA1;
}

+ (NSString *)rsaEncrypt:(NSString *)dataBase64
               publicKey:(NSString *)publicKeyBase64
                 padding:(NSString *)padding
{
  NSData *keyRaw = decodeBase64Clean(publicKeyBase64);
  NSData *plainData = decodeBase64Clean(dataBase64);
  if (!keyRaw || !plainData) return @"";

  NSData *pkcs1Data = stripX509PublicKeyHeader(keyRaw);
  NSDictionary *attrs = @{
    (__bridge id)kSecAttrKeyType: (__bridge id)kSecAttrKeyTypeRSA,
    (__bridge id)kSecAttrKeyClass: (__bridge id)kSecAttrKeyClassPublic,
  };
  CFErrorRef cfError = NULL;
  SecKeyRef pubKey = SecKeyCreateWithData((__bridge CFDataRef)pkcs1Data, (__bridge CFDictionaryRef)attrs, &cfError);
  if (!pubKey) {
    if (cfError) CFRelease(cfError);
    return @"";
  }

  SecKeyAlgorithm algo = rsaAlgorithmForPadding(padding);
  NSData *inputData = plainData;
  if (algo == kSecKeyAlgorithmRSAEncryptionRaw) {
    size_t blockSize = SecKeyGetBlockSize(pubKey);
    if (plainData.length < blockSize) {
      NSMutableData *padded = [NSMutableData dataWithLength:blockSize];
      [padded replaceBytesInRange:NSMakeRange(blockSize - plainData.length, plainData.length)
                        withBytes:plainData.bytes];
      inputData = padded;
    }
  }

  CFDataRef cipherRef = SecKeyCreateEncryptedData(pubKey, algo, (__bridge CFDataRef)inputData, &cfError);
  CFRelease(pubKey);
  if (!cipherRef) {
    if (cfError) CFRelease(cfError);
    return @"";
  }
  NSData *cipherData = (__bridge_transfer NSData *)cipherRef;
  return [cipherData base64EncodedStringWithOptions:0];
}

+ (NSString *)rsaDecrypt:(NSString *)encryptedBase64
              privateKey:(NSString *)privateKeyBase64
                 padding:(NSString *)padding
{
  NSData *keyRaw = decodeBase64Clean(privateKeyBase64);
  NSData *cipherData = decodeBase64Clean(encryptedBase64);
  if (!keyRaw || !cipherData) return @"";

  NSData *pkcs1Data = stripPKCS8PrivateKeyHeader(keyRaw);
  NSDictionary *attrs = @{
    (__bridge id)kSecAttrKeyType: (__bridge id)kSecAttrKeyTypeRSA,
    (__bridge id)kSecAttrKeyClass: (__bridge id)kSecAttrKeyClassPrivate,
  };
  CFErrorRef cfError = NULL;
  SecKeyRef privKey = SecKeyCreateWithData((__bridge CFDataRef)pkcs1Data, (__bridge CFDictionaryRef)attrs, &cfError);
  if (!privKey) {
    if (cfError) CFRelease(cfError);
    return @"";
  }

  SecKeyAlgorithm algo = rsaAlgorithmForPadding(padding);
  CFDataRef plainRef = SecKeyCreateDecryptedData(privKey, algo, (__bridge CFDataRef)cipherData, &cfError);
  CFRelease(privKey);
  if (!plainRef) {
    if (cfError) CFRelease(cfError);
    return @"";
  }
  NSData *plainData = (__bridge_transfer NSData *)plainRef;
  NSString *result = [[NSString alloc] initWithData:plainData encoding:NSUTF8StringEncoding];
  return result ?: @"";
}

#pragma mark - AES

static NSData *runAESCipher(CCOperation op, NSData *data, NSData *key, NSData *iv, NSString *mode) {
  if (!data || !key) return nil;
  // JS enum ECB_128_NoPadding maps to "AES". On Android, Cipher.getInstance("AES")
  // defaults to AES/ECB/PKCS5Padding, which matches Node createCipheriv('aes-128-ecb').
  // Treat bare "AES" the same here; only honor NoPadding when the mode string says so.
  BOOL isECB = [mode isEqualToString:@"AES"] || [mode containsString:@"ECB"];
  BOOL hasPKCS7;
  if ([mode isEqualToString:@"AES"]) {
    hasPKCS7 = YES;
  } else if ([mode containsString:@"NoPadding"]) {
    hasPKCS7 = NO;
  } else {
    hasPKCS7 = [mode containsString:@"PKCS7"] || [mode containsString:@"PKCS5"] || !isECB;
  }
  CCOptions options = 0;
  if (isECB) options |= kCCOptionECBMode;
  if (hasPKCS7) options |= kCCOptionPKCS7Padding;

  uint8_t finalIV[kCCBlockSizeAES128] = {0};
  if (iv && iv.length > 0 && !isECB) {
    memcpy(finalIV, iv.bytes, MIN(iv.length, kCCBlockSizeAES128));
  }

  size_t outCapacity = data.length + kCCBlockSizeAES128;
  NSMutableData *outData = [NSMutableData dataWithLength:outCapacity];
  size_t outMoved = 0;

  CCCryptorStatus status = CCCrypt(
    op,
    kCCAlgorithmAES,
    options,
    key.bytes,
    key.length,
    isECB ? NULL : finalIV,
    data.bytes,
    data.length,
    outData.mutableBytes,
    outCapacity,
    &outMoved
  );

  if (status != kCCSuccess) return nil;
  outData.length = outMoved;
  return outData;
}

+ (NSString *)aesEncrypt:(NSString *)dataBase64
                     key:(NSString *)keyBase64
                      iv:(NSString *)ivBase64
                    mode:(NSString *)mode
{
  NSData *data = decodeBase64Clean(dataBase64);
  NSData *key = decodeBase64Clean(keyBase64);
  NSData *iv = (ivBase64.length > 0) ? decodeBase64Clean(ivBase64) : nil;
  NSData *out = runAESCipher(kCCEncrypt, data, key, iv, mode);
  if (!out) return @"";
  return [out base64EncodedStringWithOptions:0];
}

+ (NSString *)aesDecrypt:(NSString *)dataBase64
                     key:(NSString *)keyBase64
                      iv:(NSString *)ivBase64
                    mode:(NSString *)mode
{
  NSData *data = decodeBase64Clean(dataBase64);
  NSData *key = decodeBase64Clean(keyBase64);
  NSData *iv = (ivBase64.length > 0) ? decodeBase64Clean(ivBase64) : nil;
  NSData *out = runAESCipher(kCCDecrypt, data, key, iv, mode);
  if (!out) return @"";
  NSString *result = [[NSString alloc] initWithData:out encoding:NSUTF8StringEncoding];
  return result ?: @"";
}

#pragma mark - React Native Exports

RCT_EXPORT_METHOD(generateRsaKey:(RCTPromiseResolveBlock)resolve
                  rejecter:(RCTPromiseRejectBlock)reject)
{
  dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
    NSDictionary *params = @{
      (__bridge id)kSecAttrKeyType: (__bridge id)kSecAttrKeyTypeRSA,
      (__bridge id)kSecAttrKeySizeInBits: @(2048),
    };
    CFErrorRef cfError = NULL;
    SecKeyRef privKey = SecKeyCreateRandomKey((__bridge CFDictionaryRef)params, &cfError);
    if (!privKey) {
      NSString *msg = cfError ? [(__bridge NSError *)cfError localizedDescription] : @"Failed to generate RSA key";
      if (cfError) CFRelease(cfError);
      reject(@"-1", msg, nil);
      return;
    }
    SecKeyRef pubKey = SecKeyCopyPublicKey(privKey);
    CFDataRef pubRawRef = SecKeyCopyExternalRepresentation(pubKey, &cfError);
    CFDataRef privRawRef = SecKeyCopyExternalRepresentation(privKey, &cfError);
    CFRelease(pubKey);
    CFRelease(privKey);

    if (!pubRawRef || !privRawRef) {
      if (pubRawRef) CFRelease(pubRawRef);
      if (privRawRef) CFRelease(privRawRef);
      if (cfError) CFRelease(cfError);
      reject(@"-1", @"Failed to export RSA key representation", nil);
      return;
    }

    NSData *pubX509 = wrapPKCS1PublicKeyToX509((__bridge_transfer NSData *)pubRawRef);
    NSData *privPKCS8 = wrapPKCS1PrivateKeyToPKCS8((__bridge_transfer NSData *)privRawRef);

    NSString *pubB64 = [[pubX509 base64EncodedStringWithOptions:NSDataBase64Encoding64CharacterLineLength] stringByAppendingString:@"\n"];
    NSString *privB64 = [[privPKCS8 base64EncodedStringWithOptions:NSDataBase64Encoding64CharacterLineLength] stringByAppendingString:@"\n"];
    resolve(@{
      @"publicKey": pubB64,
      @"privateKey": privB64,
    });
  });
}

RCT_EXPORT_METHOD(rsaEncrypt:(NSString *)text
                  key:(NSString *)key
                  padding:(NSString *)padding
                  resolver:(RCTPromiseResolveBlock)resolve
                  rejecter:(RCTPromiseRejectBlock)reject)
{
  resolve([LXCryptoModule rsaEncrypt:text publicKey:key padding:padding]);
}

RCT_EXPORT_METHOD(rsaDecrypt:(NSString *)text
                  key:(NSString *)key
                  padding:(NSString *)padding
                  resolver:(RCTPromiseResolveBlock)resolve
                  rejecter:(RCTPromiseRejectBlock)reject)
{
  resolve([LXCryptoModule rsaDecrypt:text privateKey:key padding:padding]);
}

RCT_EXPORT_BLOCKING_SYNCHRONOUS_METHOD(rsaEncryptSync:(NSString *)text
                                       key:(NSString *)key
                                       padding:(NSString *)padding)
{
  return [LXCryptoModule rsaEncrypt:text publicKey:key padding:padding];
}

RCT_EXPORT_BLOCKING_SYNCHRONOUS_METHOD(rsaDecryptSync:(NSString *)text
                                       key:(NSString *)key
                                       padding:(NSString *)padding)
{
  return [LXCryptoModule rsaDecrypt:text privateKey:key padding:padding];
}

RCT_EXPORT_METHOD(aesEncrypt:(NSString *)text
                  key:(NSString *)key
                  iv:(NSString *)iv
                  mode:(NSString *)mode
                  resolver:(RCTPromiseResolveBlock)resolve
                  rejecter:(RCTPromiseRejectBlock)reject)
{
  resolve([LXCryptoModule aesEncrypt:text key:key iv:iv mode:mode]);
}

RCT_EXPORT_METHOD(aesDecrypt:(NSString *)text
                  key:(NSString *)key
                  iv:(NSString *)iv
                  mode:(NSString *)mode
                  resolver:(RCTPromiseResolveBlock)resolve
                  rejecter:(RCTPromiseRejectBlock)reject)
{
  resolve([LXCryptoModule aesDecrypt:text key:key iv:iv mode:mode]);
}

RCT_EXPORT_BLOCKING_SYNCHRONOUS_METHOD(aesEncryptSync:(NSString *)text
                                       key:(NSString *)key
                                       iv:(NSString *)iv
                                       mode:(NSString *)mode)
{
  return [LXCryptoModule aesEncrypt:text key:key iv:iv mode:mode];
}

RCT_EXPORT_BLOCKING_SYNCHRONOUS_METHOD(aesDecryptSync:(NSString *)text
                                       key:(NSString *)key
                                       iv:(NSString *)iv
                                       mode:(NSString *)mode)
{
  return [LXCryptoModule aesDecrypt:text key:key iv:iv mode:mode];
}

RCT_EXPORT_METHOD(sha1:(NSString *)input
                  resolver:(RCTPromiseResolveBlock)resolve
                  rejecter:(RCTPromiseRejectBlock)reject)
{
  if (!input) {
    reject(@"SHA1_ERROR", @"Input is nil", nil);
    return;
  }
  NSData *data = [input dataUsingEncoding:NSUTF8StringEncoding];
  unsigned char digest[CC_SHA1_DIGEST_LENGTH];
  CC_SHA1(data.bytes, (CC_LONG)data.length, digest);
  NSMutableString *hex = [NSMutableString stringWithCapacity:CC_SHA1_DIGEST_LENGTH * 2];
  for (int i = 0; i < CC_SHA1_DIGEST_LENGTH; i++) {
    [hex appendFormat:@"%02x", digest[i]];
  }
  resolve(hex);
}

@end
