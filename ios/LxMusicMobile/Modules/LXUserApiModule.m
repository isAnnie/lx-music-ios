#import "LXUserApiModule.h"
#import "LXCryptoModule.h"
#import <JavaScriptCore/JavaScriptCore.h>
#import <CommonCrypto/CommonDigest.h>

@interface LXUserApiModule ()
@property (nonatomic, strong) dispatch_queue_t jsQueue;
@property (nonatomic, strong) JSContext *jsContext;
@property (nonatomic, copy) NSString *secretKey;
@property (nonatomic, assign) BOOL inited;
@property (nonatomic, assign) BOOL hasListeners;
@end

@implementation LXUserApiModule

RCT_EXPORT_MODULE(UserApiModule);

- (instancetype)init {
  if (self = [super init]) {
    _jsQueue = dispatch_queue_create("cn.toside.music.mobile.userapi", DISPATCH_QUEUE_SERIAL);
  }
  return self;
}

+ (BOOL)requiresMainQueueSetup {
  return NO;
}

- (NSArray<NSString *> *)supportedEvents {
  return @[@"api-action"];
}

- (void)startObserving {
  self.hasListeners = YES;
}

- (void)stopObserving {
  self.hasListeners = NO;
}

- (void)emitAction:(NSString *)action data:(NSString *)data {
  if (!self.hasListeners) return;
  NSMutableDictionary *params = [NSMutableDictionary dictionary];
  params[@"action"] = action ?: @"";
  if (data) params[@"data"] = data;
  [self sendEventWithName:@"api-action" body:params];
}

- (void)emitLog:(NSString *)type message:(NSString *)msg {
  if (!self.hasListeners) return;
  [self sendEventWithName:@"api-action" body:@{
    @"action": @"log",
    @"type": type ?: @"log",
    @"log": msg ?: @"",
  }];
}

- (void)emitInitFailed:(NSString *)errorMessage {
  if (!self.hasListeners) return;
  [self sendEventWithName:@"api-action" body:@{
    @"action": @"init",
    @"errorMessage": errorMessage ?: @"Init failed",
    @"data": @"{ \"info\": null, \"status\": false, \"errorMessage\": \"Create JavaScript Env Failed\" }",
  }];
  [self emitLog:@"error" message:errorMessage ?: @"Init failed"];
}

- (void)callJSWithAction:(NSString *)action data:(NSString *)data {
  if (!self.jsContext || !self.secretKey) return;
  JSValue *fn = self.jsContext[@"__lx_native__"];
  if (!fn || [fn isUndefined]) return;
  if (data != nil) {
    [fn callWithArguments:@[self.secretKey, action, data]];
  } else {
    [fn callWithArguments:@[self.secretKey, action]];
  }
}

- (void)setupEnvInContext:(JSContext *)ctx key:(NSString *)key {
  __weak typeof(self) weakSelf = self;

  ctx.exceptionHandler = ^(JSContext *context, JSValue *exception) {
    __strong typeof(weakSelf) strongSelf = weakSelf;
    if (!strongSelf) return;
    NSString *msg = [exception toString] ?: @"Unknown JS error";
    if (msg.length > 1024) msg = [[msg substringToIndex:1024] stringByAppendingString:@"..."];
    [strongSelf emitLog:@"error" message:[NSString stringWithFormat:@"JS error: %@", msg]];
    if (!strongSelf.inited) {
      strongSelf.inited = YES;
      [strongSelf emitInitFailed:msg];
    }
  };

  // Console forwarding
  JSValue *consoleObj = [JSValue valueWithNewObjectInContext:ctx];
  for (NSString *level in @[@"log", @"info", @"warn", @"error", @"debug"]) {
    consoleObj[level] = ^{
      __strong typeof(weakSelf) strongSelf = weakSelf;
      if (!strongSelf) return;
      NSArray<JSValue *> *args = [JSContext currentArguments];
      NSMutableArray<NSString *> *parts = [NSMutableArray arrayWithCapacity:args.count];
      for (JSValue *v in args) {
        [parts addObject:[v toString] ?: @"undefined"];
      }
      [strongSelf emitLog:level message:[parts componentsJoinedByString:@" "]];
    };
  }
  ctx[@"console"] = consoleObj;

  // Native bridge callback
  ctx[@"__lx_native_call__"] = ^(NSString *callKey, NSString *action, NSString *data) {
    __strong typeof(weakSelf) strongSelf = weakSelf;
    if (!strongSelf || ![callKey isEqualToString:key]) return;
    if ([action isEqualToString:@"init"]) {
      if (strongSelf.inited) return;
      strongSelf.inited = YES;
    }
    [strongSelf emitAction:action data:data];
  };

  ctx[@"__lx_native_call__utils_str2b64"] = ^NSString *(NSString *str) {
    if (!str) return @"";
    NSData *data = [str dataUsingEncoding:NSUTF8StringEncoding];
    return [data base64EncodedStringWithOptions:0] ?: @"";
  };

  ctx[@"__lx_native_call__utils_b642buf"] = ^NSString *(NSString *b64) {
    if (!b64) return @"[]";
    NSData *data = [[NSData alloc] initWithBase64EncodedString:b64 options:NSDataBase64DecodingIgnoreUnknownCharacters];
    if (!data) return @"[]";
    const uint8_t *bytes = data.bytes;
    NSMutableString *arr = [NSMutableString stringWithString:@"["];
    for (NSUInteger i = 0; i < data.length; i++) {
      if (i > 0) [arr appendString:@","];
      [arr appendFormat:@"%u", (unsigned int)bytes[i]];
    }
    [arr appendString:@"]"];
    return arr;
  };

  ctx[@"__lx_native_call__utils_str2md5"] = ^NSString *(NSString *encodedStr) {
    if (!encodedStr) return @"";
    NSString *decoded = [encodedStr stringByRemovingPercentEncoding] ?: encodedStr;
    NSData *data = [decoded dataUsingEncoding:NSUTF8StringEncoding];
    unsigned char digest[CC_MD5_DIGEST_LENGTH];
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    CC_MD5(data.bytes, (CC_LONG)data.length, digest);
#pragma clang diagnostic pop
    NSMutableString *hex = [NSMutableString stringWithCapacity:CC_MD5_DIGEST_LENGTH * 2];
    for (int i = 0; i < CC_MD5_DIGEST_LENGTH; i++) {
      [hex appendFormat:@"%02x", digest[i]];
    }
    return hex;
  };

  ctx[@"__lx_native_call__utils_aes_encrypt"] = ^NSString *(NSString *data, NSString *k, NSString *iv, NSString *mode) {
    return [LXCryptoModule aesEncrypt:data key:k iv:iv mode:mode] ?: @"";
  };

  ctx[@"__lx_native_call__utils_rsa_encrypt"] = ^NSString *(NSString *data, NSString *pubKey, NSString *padding) {
    return [LXCryptoModule rsaEncrypt:data publicKey:pubKey padding:padding] ?: @"";
  };

  ctx[@"__lx_native_call__set_timeout"] = ^(NSNumber *timeoutId, NSNumber *delayMs) {
    __strong typeof(weakSelf) strongSelf = weakSelf;
    if (!strongSelf) return;
    int64_t ms = MAX(0, [delayMs longLongValue]);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, ms * NSEC_PER_MSEC), strongSelf.jsQueue, ^{
      __strong typeof(weakSelf) innerSelf = weakSelf;
      if (!innerSelf || ![innerSelf.secretKey isEqualToString:key]) return;
      [innerSelf callJSWithAction:@"__set_timeout__" data:[NSString stringWithFormat:@"%@", timeoutId]];
    });
  };
}

RCT_EXPORT_METHOD(loadScript:(NSDictionary *)data)
{
  dispatch_async(self.jsQueue, ^{
    self.jsContext = nil;
    self.inited = NO;
    self.secretKey = [[NSUUID UUID] UUIDString];

    NSString *preloadPath = [[NSBundle mainBundle] pathForResource:@"user-api-preload" ofType:@"js"];
    NSError *readErr = nil;
    NSString *preloadScript = preloadPath ? [NSString stringWithContentsOfFile:preloadPath encoding:NSUTF8StringEncoding error:&readErr] : nil;
    if (!preloadScript) {
      [self emitInitFailed:@"user-api-preload.js not found in app bundle"];
      return;
    }

    JSVirtualMachine *vm = [[JSVirtualMachine alloc] init];
    JSContext *ctx = [[JSContext alloc] initWithVirtualMachine:vm];
    self.jsContext = ctx;
    [self setupEnvInContext:ctx key:self.secretKey];

    [ctx evaluateScript:preloadScript];
    JSValue *setupFn = ctx[@"lx_setup"];
    if (!setupFn || [setupFn isUndefined]) {
      [self emitInitFailed:@"lx_setup not found after evaluating preload script"];
      return;
    }

    NSString *scriptId = data[@"id"] ?: @"";
    NSString *name = data[@"name"] ?: @"Unknown";
    NSString *desc = data[@"description"] ?: @"";
    NSString *version = data[@"version"] ?: @"";
    NSString *author = data[@"author"] ?: @"";
    NSString *homepage = data[@"homepage"] ?: @"";
    NSString *rawScript = data[@"script"] ?: @"";

    [setupFn callWithArguments:@[
      self.secretKey,
      scriptId,
      name,
      desc,
      version,
      author,
      homepage,
      rawScript,
    ]];

    [ctx evaluateScript:rawScript];
  });
}

RCT_EXPORT_METHOD(sendAction:(NSString *)action info:(NSString *)info)
{
  dispatch_async(self.jsQueue, ^{
    [self callJSWithAction:action data:info];
  });
}

RCT_EXPORT_METHOD(destroy)
{
  dispatch_async(self.jsQueue, ^{
    self.secretKey = nil;
    self.jsContext = nil;
    self.inited = NO;
  });
}

@end
