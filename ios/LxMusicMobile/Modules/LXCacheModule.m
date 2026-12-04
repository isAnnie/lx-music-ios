#import "LXCacheModule.h"

@implementation LXCacheModule

RCT_EXPORT_MODULE(CacheModule);

+ (unsigned long long)folderSizeAtPath:(NSString *)folderPath {
  NSFileManager *manager = [NSFileManager defaultManager];
  if (![manager fileExistsAtPath:folderPath]) return 0;
  unsigned long long totalSize = 0;
  NSDirectoryEnumerator *enumerator = [manager enumeratorAtPath:folderPath];
  NSString *fileName;
  while ((fileName = [enumerator nextObject]) != nil) {
    NSString *fullPath = [folderPath stringByAppendingPathComponent:fileName];
    NSDictionary *attrs = [manager attributesOfItemAtPath:fullPath error:nil];
    if (attrs && [attrs.fileType isEqualToString:NSFileTypeRegular]) {
      totalSize += [attrs fileSize];
    }
  }
  return totalSize;
}

+ (void)clearDirectoryAtPath:(NSString *)folderPath {
  NSFileManager *manager = [NSFileManager defaultManager];
  NSArray<NSString *> *contents = [manager contentsOfDirectoryAtPath:folderPath error:nil];
  for (NSString *item in contents) {
    NSString *fullPath = [folderPath stringByAppendingPathComponent:item];
    [manager removeItemAtPath:fullPath error:nil];
  }
}

RCT_EXPORT_METHOD(getAppCacheSize:(RCTPromiseResolveBlock)resolve
                  rejecter:(RCTPromiseRejectBlock)reject)
{
  dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
    NSString *cachesDir = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject;
    NSString *tempDir = NSTemporaryDirectory();
    unsigned long long size = 0;
    if (cachesDir) size += [LXCacheModule folderSizeAtPath:cachesDir];
    if (tempDir) size += [LXCacheModule folderSizeAtPath:tempDir];
    resolve(@(size));
  });
}

RCT_EXPORT_METHOD(clearAppCache:(RCTPromiseResolveBlock)resolve
                  rejecter:(RCTPromiseRejectBlock)reject)
{
  dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
    NSString *cachesDir = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject;
    NSString *tempDir = NSTemporaryDirectory();
    if (cachesDir) [LXCacheModule clearDirectoryAtPath:cachesDir];
    if (tempDir) [LXCacheModule clearDirectoryAtPath:tempDir];
    resolve(nil);
  });
}

@end
