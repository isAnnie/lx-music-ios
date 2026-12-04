#import <React/RCTBridgeModule.h>

@interface LXCryptoModule : NSObject <RCTBridgeModule>

+ (NSString *)aesEncrypt:(NSString *)dataBase64
                     key:(NSString *)keyBase64
                      iv:(NSString *)ivBase64
                    mode:(NSString *)mode;

+ (NSString *)aesDecrypt:(NSString *)dataBase64
                     key:(NSString *)keyBase64
                      iv:(NSString *)ivBase64
                    mode:(NSString *)mode;

+ (NSString *)rsaEncrypt:(NSString *)dataBase64
               publicKey:(NSString *)publicKeyBase64
                 padding:(NSString *)padding;

+ (NSString *)rsaDecrypt:(NSString *)encryptedBase64
              privateKey:(NSString *)privateKeyBase64
                 padding:(NSString *)padding;

@end
