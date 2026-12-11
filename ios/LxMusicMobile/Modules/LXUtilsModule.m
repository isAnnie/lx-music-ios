#import "LXUtilsModule.h"
#import <UserNotifications/UserNotifications.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <ifaddrs.h>
#import <arpa/inet.h>

@interface LXUtilsModule ()
@property (nonatomic, assign) BOOL hasListeners;
@property (nonatomic, assign) BOOL observingWindowSize;
@property (nonatomic, copy) RCTPromiseResolveBlock pickerResolve;
@property (nonatomic, copy) RCTPromiseRejectBlock pickerReject;
@end

@implementation LXUtilsModule

RCT_EXPORT_MODULE(UtilsModule);

+ (BOOL)requiresMainQueueSetup {
  return YES;
}

- (NSArray<NSString *> *)supportedEvents {
  return @[@"screen-state", @"screen-size-changed"];
}

- (void)startObserving {
  self.hasListeners = YES;
}

- (void)stopObserving {
  self.hasListeners = NO;
}

- (NSDictionary *)constantsToExport {
  __block NSDictionary *insets = @{
    @"top": @(44.0),
    @"bottom": @(0.0),
    @"left": @(0.0),
    @"right": @(0.0),
  };
  if ([NSThread isMainThread]) {
    insets = [self currentSafeAreaInsetsDict];
  } else {
    dispatch_sync(dispatch_get_main_queue(), ^{
      insets = [self currentSafeAreaInsetsDict];
    });
  }
  return @{
    @"statusBarHeight": insets[@"top"],
    @"safeAreaInsets": insets,
  };
}

- (CGFloat)currentSafeAreaTop {
  return [[self currentSafeAreaInsetsDict][@"top"] doubleValue];
}

- (NSDictionary *)currentSafeAreaInsetsDict {
  UIWindow *window = [self activeKeyWindow];
  if (window) {
    UIEdgeInsets insets = window.safeAreaInsets;
    return @{
      @"top": @(insets.top > 0 ? insets.top : 20.0),
      @"bottom": @(insets.bottom),
      @"left": @(insets.left),
      @"right": @(insets.right),
    };
  }
  return @{
    @"top": @(20.0),
    @"bottom": @(0.0),
    @"left": @(0.0),
    @"right": @(0.0),
  };
}

- (UIWindow *)activeKeyWindow {
  for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
    if (scene.activationState == UISceneActivationStateForegroundActive && [scene isKindOfClass:[UIWindowScene class]]) {
      UIWindowScene *windowScene = (UIWindowScene *)scene;
      for (UIWindow *w in windowScene.windows) {
        if (w.isKeyWindow) return w;
      }
      if (windowScene.windows.firstObject) return windowScene.windows.firstObject;
    }
  }
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
  return UIApplication.sharedApplication.keyWindow;
#pragma clang diagnostic pop
}

- (UIViewController *)topViewController {
  UIViewController *vc = [self activeKeyWindow].rootViewController;
  while (vc.presentedViewController) {
    vc = vc.presentedViewController;
  }
  return vc;
}

RCT_EXPORT_METHOD(exitApp) {
  exit(0);
}

RCT_EXPORT_METHOD(getSupportedAbis:(RCTPromiseResolveBlock)resolve
                  rejecter:(RCTPromiseRejectBlock)reject) {
  resolve(@[@"arm64"]);
}

RCT_EXPORT_METHOD(installApk:(NSString *)filePath
                  authority:(NSString *)authority
                  resolver:(RCTPromiseResolveBlock)resolve
                  rejecter:(RCTPromiseRejectBlock)reject) {
  reject(@"UNSUPPORTED", @"installApk is only supported on Android", nil);
}

RCT_EXPORT_METHOD(screenkeepAwake) {
  dispatch_async(dispatch_get_main_queue(), ^{
    UIApplication.sharedApplication.idleTimerDisabled = YES;
  });
}

RCT_EXPORT_METHOD(screenUnkeepAwake) {
  dispatch_async(dispatch_get_main_queue(), ^{
    UIApplication.sharedApplication.idleTimerDisabled = NO;
  });
}

RCT_EXPORT_METHOD(getWIFIIPV4Address:(RCTPromiseResolveBlock)resolve
                  rejecter:(RCTPromiseRejectBlock)reject) {
  NSString *address = @"0.0.0.0";
  struct ifaddrs *interfaces = NULL;
  if (getifaddrs(&interfaces) == 0) {
    struct ifaddrs *temp = interfaces;
    while (temp != NULL) {
      if (temp->ifa_addr && temp->ifa_addr->sa_family == AF_INET) {
        NSString *name = [NSString stringWithUTF8String:temp->ifa_name];
        if ([name isEqualToString:@"en0"]) {
          char ip[INET_ADDRSTRLEN];
          inet_ntop(AF_INET, &((struct sockaddr_in *)temp->ifa_addr)->sin_addr, ip, sizeof(ip));
          address = [NSString stringWithUTF8String:ip];
          break;
        }
      }
      temp = temp->ifa_next;
    }
    freeifaddrs(interfaces);
  }
  resolve(address);
}

RCT_EXPORT_METHOD(getDeviceName:(RCTPromiseResolveBlock)resolve
                  rejecter:(RCTPromiseRejectBlock)reject) {
  dispatch_async(dispatch_get_main_queue(), ^{
    resolve(UIDevice.currentDevice.name ?: @"iPhone");
  });
}

RCT_EXPORT_METHOD(isNotificationsEnabled:(RCTPromiseResolveBlock)resolve
                  rejecter:(RCTPromiseRejectBlock)reject) {
  [[UNUserNotificationCenter currentNotificationCenter] getNotificationSettingsWithCompletionHandler:^(UNNotificationSettings *settings) {
    BOOL enabled = (settings.authorizationStatus == UNAuthorizationStatusAuthorized ||
                    settings.authorizationStatus == UNAuthorizationStatusProvisional);
    resolve(@(enabled));
  }];
}

RCT_EXPORT_METHOD(openNotificationPermissionActivity:(RCTPromiseResolveBlock)resolve
                  rejecter:(RCTPromiseRejectBlock)reject) {
  [[UNUserNotificationCenter currentNotificationCenter] requestAuthorizationWithOptions:(UNAuthorizationOptionAlert | UNAuthorizationOptionSound | UNAuthorizationOptionBadge)
                                                                    completionHandler:^(BOOL granted, NSError *error) {
    if (granted) {
      resolve(@(YES));
      return;
    }
    dispatch_async(dispatch_get_main_queue(), ^{
      NSURL *url = [NSURL URLWithString:UIApplicationOpenSettingsURLString];
      if (url && [[UIApplication sharedApplication] canOpenURL:url]) {
        [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:^(BOOL success) {
          resolve(@(success));
        }];
      } else {
        resolve(@(NO));
      }
    });
  }];
}

RCT_EXPORT_METHOD(shareText:(NSString *)shareTitle
                  title:(NSString *)title
                  text:(NSString *)text) {
  dispatch_async(dispatch_get_main_queue(), ^{
    UIViewController *vc = [self topViewController];
    if (!vc) return;
    UIActivityViewController *activityVC = [[UIActivityViewController alloc] initWithActivityItems:@[text ?: @""] applicationActivities:nil];
    if (activityVC.popoverPresentationController) {
      activityVC.popoverPresentationController.sourceView = vc.view;
      activityVC.popoverPresentationController.sourceRect = CGRectMake(vc.view.bounds.size.width / 2.0, vc.view.bounds.size.height / 2.0, 1, 1);
    }
    [vc presentViewController:activityVC animated:YES completion:nil];
  });
}

RCT_EXPORT_METHOD(getSystemLocales:(RCTPromiseResolveBlock)resolve
                  rejecter:(RCTPromiseRejectBlock)reject) {
  NSString *lang = NSLocale.preferredLanguages.firstObject ?: @"zh-Hans-CN";
  NSString *lower = [lang lowercaseString];
  if ([lower hasPrefix:@"zh-hant"] || [lower containsString:@"tw"] || [lower containsString:@"hk"]) {
    resolve(@"zh_tw");
  } else if ([lower hasPrefix:@"zh"]) {
    resolve(@"zh_cn");
  } else {
    resolve(@"en_us");
  }
}

RCT_EXPORT_METHOD(getWindowSize:(RCTPromiseResolveBlock)resolve
                  rejecter:(RCTPromiseRejectBlock)reject) {
  dispatch_async(dispatch_get_main_queue(), ^{
    UIScreen *screen = [UIScreen mainScreen];
    CGFloat scale = screen.scale;
    CGRect bounds = screen.bounds;
    resolve(@{
      @"width": @((NSInteger)llround(bounds.size.width * scale)),
      @"height": @((NSInteger)llround(bounds.size.height * scale)),
    });
  });
}

RCT_EXPORT_METHOD(listenWindowSizeChanged) {
  if (self.observingWindowSize) return;
  self.observingWindowSize = YES;
  dispatch_async(dispatch_get_main_queue(), ^{
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(handleOrientationChange)
                                                 name:UIDeviceOrientationDidChangeNotification
                                               object:nil];
  });
}

- (void)handleOrientationChange {
  if (!self.hasListeners) return;
  UIScreen *screen = [UIScreen mainScreen];
  CGFloat scale = screen.scale;
  CGRect bounds = screen.bounds;
  NSDictionary *insets = [self currentSafeAreaInsetsDict];
  [self sendEventWithName:@"screen-size-changed" body:@{
    @"width": @((NSInteger)llround(bounds.size.width * scale)),
    @"height": @((NSInteger)llround(bounds.size.height * scale)),
    @"safeAreaInsets": insets,
  }];
}

RCT_EXPORT_METHOD(getSafeAreaInsets:(RCTPromiseResolveBlock)resolve
                  rejecter:(RCTPromiseRejectBlock)reject) {
  dispatch_async(dispatch_get_main_queue(), ^{
    resolve([self currentSafeAreaInsetsDict]);
  });
}

RCT_EXPORT_METHOD(isIgnoringBatteryOptimization:(RCTPromiseResolveBlock)resolve
                  rejecter:(RCTPromiseRejectBlock)reject) {
  resolve(@(YES));
}

RCT_EXPORT_METHOD(requestIgnoreBatteryOptimization:(RCTPromiseResolveBlock)resolve
                  rejecter:(RCTPromiseRejectBlock)reject) {
  resolve(@(YES));
}

#pragma mark - iOS Native Toast

RCT_EXPORT_METHOD(showToast:(NSString *)message
                  duration:(NSString *)duration
                  position:(NSString *)position) {
  if (!message || message.length == 0) return;
  dispatch_async(dispatch_get_main_queue(), ^{
    UIWindow *window = [self activeKeyWindow];
    if (!window) return;

    UILabel *label = [[UILabel alloc] init];
    label.text = message;
    label.textColor = [UIColor whiteColor];
    label.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.78];
    label.font = [UIFont systemFontOfSize:14.0];
    label.textAlignment = NSTextAlignmentCenter;
    label.numberOfLines = 0;
    label.layer.cornerRadius = 18.0;
    label.clipsToBounds = YES;
    label.alpha = 0.0;

    CGFloat maxWidth = window.bounds.size.width - 64.0;
    CGSize textSize = [label sizeThatFits:CGSizeMake(maxWidth - 28.0, CGFLOAT_MAX)];
    CGFloat width = MIN(maxWidth, textSize.width + 28.0);
    CGFloat height = MAX(36.0, textSize.height + 16.0);
    CGFloat x = (window.bounds.size.width - width) / 2.0;
    CGFloat y;
    if ([position isEqualToString:@"top"]) {
      y = window.safeAreaInsets.top + 60.0;
    } else if ([position isEqualToString:@"center"]) {
      y = (window.bounds.size.height - height) / 2.0;
    } else {
      y = window.bounds.size.height - window.safeAreaInsets.bottom - height - 80.0;
    }
    label.frame = CGRectMake(x, y, width, height);
    [window addSubview:label];

    NSTimeInterval stayTime = [duration isEqualToString:@"long"] ? 3.2 : 1.8;
    [UIView animateWithDuration:0.2 animations:^{
      label.alpha = 1.0;
    } completion:^(BOOL finished) {
      [UIView animateWithDuration:0.25 delay:stayTime options:0 animations:^{
        label.alpha = 0.0;
      } completion:^(BOOL done) {
        [label removeFromSuperview];
      }];
    }];
  });
}

#pragma mark - iOS Document Picker (for importing custom sources / playlists)

RCT_EXPORT_METHOD(openDocument:(NSDictionary *)options
                  resolver:(RCTPromiseResolveBlock)resolve
                  rejecter:(RCTPromiseRejectBlock)reject) {
  dispatch_async(dispatch_get_main_queue(), ^{
    UIViewController *vc = [self topViewController];
    if (!vc) {
      reject(@"NO_VC", @"No active view controller", nil);
      return;
    }
    self.pickerResolve = resolve;
    self.pickerReject = reject;

    UIDocumentPickerViewController *picker;
    if (@available(iOS 14.0, *)) {
      picker = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeItem] asCopy:YES];
    } else {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
      picker = [[UIDocumentPickerViewController alloc] initWithDocumentTypes:@[@"public.item"] inMode:UIDocumentPickerModeImport];
#pragma clang diagnostic pop
    }
    picker.delegate = self;
    picker.allowsMultipleSelection = NO;
    [vc presentViewController:picker animated:YES completion:nil];
  });
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
  NSURL *url = urls.firstObject;
  if (!url) {
    if (self.pickerResolve) self.pickerResolve(nil);
    self.pickerResolve = nil;
    self.pickerReject = nil;
    return;
  }
  NSString *path = url.path;
  NSString *name = url.lastPathComponent ?: @"";
  NSDictionary *attrs = [[NSFileManager defaultManager] attributesOfItemAtPath:path error:nil];
  unsigned long long size = attrs ? [attrs fileSize] : 0;
  if (self.pickerResolve) {
    NSString *resolvedPath = path ?: @"";
    // `data` 与 Android openDocument 对齐，供 ChoosePath 等业务统一读取
    self.pickerResolve(@{
      @"path": resolvedPath,
      @"uri": resolvedPath,
      @"data": resolvedPath,
      @"name": name,
      @"size": @(size),
      @"type": @"file",
    });
  }
  self.pickerResolve = nil;
  self.pickerReject = nil;
}

- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller {
  if (self.pickerResolve) self.pickerResolve(nil);
  self.pickerResolve = nil;
  self.pickerReject = nil;
}

@end
