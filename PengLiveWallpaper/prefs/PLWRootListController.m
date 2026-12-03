#import <Preferences/PSListController.h>
#import <Preferences/PSSpecifier.h>
#import <PhotosUI/PhotosUI.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <ImageIO/ImageIO.h>
#import <AVFoundation/AVFoundation.h>
#import "../PLWCommon.h"

@interface PLWRootListController : PSListController <PHPickerViewControllerDelegate>
@property(nonatomic, copy) NSString *pendingSlot;
@property(nonatomic) BOOL importing;
@end

@implementation PLWRootListController
- (NSArray *)specifiers {
    if (!_specifiers) {
        NSMutableArray *items = [NSMutableArray array];
        PSSpecifier *group = [PSSpecifier preferenceSpecifierNamed:@"鹏 · 视频 / 照片壁纸" target:self set:NULL get:NULL detail:Nil cell:PSGroupCell edit:Nil];
        [group setProperty:@"iOS 16 rootless · 安装后首次需重新启动 SpringBoard。素材仅保存在本机。" forKey:@"footerText"];
        [items addObject:group];
        [items addObject:[self toggle:@"启用插件" key:@"enabled" defaultValue:NO]];
        [items addObject:[self toggle:@"低电量模式暂停视频" key:@"pauseLowPower" defaultValue:YES]];
        for (NSString *slot in @[@"lock", @"home"]) {
            BOOL lock = [slot isEqual:@"lock"];
            [items addObject:[PSSpecifier preferenceSpecifierNamed:lock ? @"锁屏" : @"主屏幕" target:self set:NULL get:NULL detail:Nil cell:PSGroupCell edit:Nil]];
            [items addObject:[self toggle:@"启用此屏壁纸" key:[slot stringByAppendingString:@"Enabled"] defaultValue:YES]];
            PSSpecifier *pick = [PSSpecifier preferenceSpecifierNamed:@"从照片选择图片 / 视频" target:self set:NULL get:NULL detail:Nil cell:PSButtonCell edit:Nil];
            pick.buttonAction = @selector(pick:); [pick setProperty:slot forKey:@"slot"]; [items addObject:pick];
            PSSpecifier *clear = [PSSpecifier preferenceSpecifierNamed:@"清除此屏选择（恢复系统壁纸）" target:self set:NULL get:NULL detail:Nil cell:PSButtonCell edit:Nil];
            clear.buttonAction = @selector(clear:); [clear setProperty:slot forKey:@"slot"]; [items addObject:clear];
            NSDictionary *value = PLWReadPrefs()[slot];
            NSString *status = [value isKindOfClass:NSDictionary.class] ?
                [NSString stringWithFormat:@"当前：%@ · %@", [value[@"kind"] isEqual:@"video"] ? @"视频" : @"照片", value[@"name"] ?: @"已导入"] : @"当前：系统壁纸";
            PSSpecifier *foot = [PSSpecifier preferenceSpecifierNamed:@"" target:self set:NULL get:NULL detail:Nil cell:PSGroupCell edit:Nil];
            [foot setProperty:status forKey:@"footerText"]; [items addObject:foot];
        }
        PSSpecifier *notes = [PSSpecifier preferenceSpecifierNamed:@"使用提示" target:self set:NULL get:NULL detail:Nil cell:PSGroupCell edit:Nil];
        [notes setProperty:@"视频静音、循环、填充裁剪；息屏/应用前台时暂停，低电量及过热时暂停。建议使用短的 1080p H.264 视频。新式锁屏海报可能不兼容，请先使用普通照片壁纸；本插件不改变系统壁纸数据库。关闭总开关即可恢复。导入期间请勿退出设置。" forKey:@"footerText"];
        [items addObject:notes]; _specifiers = items;
    } return _specifiers;
}
- (PSSpecifier *)toggle:(NSString *)name key:(NSString *)key defaultValue:(BOOL)value {
    PSSpecifier *s = [PSSpecifier preferenceSpecifierNamed:name target:self set:@selector(setValue:specifier:) get:@selector(valueForSpecifier:) detail:Nil cell:PSSwitchCell edit:Nil];
    [s setProperty:key forKey:@"key"]; [s setProperty:@(value) forKey:@"default"]; return s;
}
- (id)valueForSpecifier:(PSSpecifier *)specifier {
    NSString *key = [specifier propertyForKey:@"key"];
    if ([key isEqual:@"enabled"]) return @(PLWEnabled(PLWReadPrefs()));
    return PLWReadPrefs()[key] ?: [specifier propertyForKey:@"default"];
}
- (void)setValue:(id)value specifier:(PSSpecifier *)specifier {
    NSMutableDictionary *p = [PLWReadPrefs() mutableCopy];
    NSString *key = [specifier propertyForKey:@"key"];
    p[key] = value;
    if ([key isEqual:@"enabled"]) p[@"safetyRevision"] = @101;
    if (!PLWWritePrefs(p)) [self message:@"无法保存设置，请检查 mobile 用户目录权限。"];
}
- (void)message:(NSString *)text {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"PengLiveWallpaper" message:text preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}
- (void)clear:(PSSpecifier *)specifier {
    if (self.importing || self.pendingSlot) return;
    NSString *slot = [specifier propertyForKey:@"slot"];
    NSMutableDictionary *p = [PLWReadPrefs() mutableCopy];
    NSString *old = PLWMediaPath(p[slot][@"file"]);
    [p removeObjectForKey:slot];
    if (!PLWWritePrefs(p)) { [self message:@"清除失败，未更改原选择。"]; return; }
    if (old) [NSFileManager.defaultManager removeItemAtPath:old error:nil];
    [self reloadSpecifiers];
}
- (void)pick:(PSSpecifier *)specifier {
    if (self.importing || self.pendingSlot) return;
    self.pendingSlot = [specifier propertyForKey:@"slot"];
    PHPickerConfiguration *config = [[PHPickerConfiguration alloc] init];
    config.selectionLimit = 1;
    config.filter = [PHPickerFilter anyFilterMatchingSubfilters:@[PHPickerFilter.imagesFilter, PHPickerFilter.videosFilter]];
    config.preferredAssetRepresentationMode = PHPickerConfigurationAssetRepresentationModeCompatible;
    PHPickerViewController *picker = [[PHPickerViewController alloc] initWithConfiguration:config];
    picker.delegate = self; [self presentViewController:picker animated:YES completion:nil];
}
- (void)picker:(PHPickerViewController *)picker didFinishPicking:(NSArray<PHPickerResult *> *)results {
    NSString *slot = self.pendingSlot; self.pendingSlot = nil;
    [picker dismissViewControllerAnimated:YES completion:nil];
    if (!results.count || !slot) return;
    NSItemProvider *provider = results.firstObject.itemProvider;
    BOOL video = [provider hasItemConformingToTypeIdentifier:UTTypeMovie.identifier];
    NSString *type = video ? UTTypeMovie.identifier : UTTypeImage.identifier;
    if (![provider hasItemConformingToTypeIdentifier:type]) { [self message:@"不支持的素材类型。"]; return; }
    NSError *directoryError = nil;
    [NSFileManager.defaultManager createDirectoryAtPath:PLWMediaDirectory withIntermediateDirectories:YES
        attributes:@{NSFilePosixPermissions:@0700, NSFileProtectionKey:NSFileProtectionCompleteUntilFirstUserAuthentication} error:&directoryError];
    chmod(PLWMediaDirectory.fileSystemRepresentation, 0700);
    if (directoryError) { [self message:directoryError.localizedDescription]; return; }
    self.importing = YES;
    self.navigationItem.prompt = @"正在下载 / 导入素材，请勿退出…";
    [provider loadFileRepresentationForTypeIdentifier:type completionHandler:^(NSURL *url, NSError *error) {
        // Provider URLs expire when this completion returns. Copy synchronously FIRST.
        NSString *staging = [PLWMediaDirectory stringByAppendingPathComponent:[@".import-" stringByAppendingString:NSUUID.UUID.UUIDString]];
        NSError *copyError = error;
        BOOL copied = url && [NSFileManager.defaultManager copyItemAtURL:url toURL:[NSURL fileURLWithPath:staging] error:&copyError];
        if (!copied) { [self finishImport:nil slot:slot error:copyError.localizedDescription ?: @"无法读取相册文件（iCloud 下载可能失败）。"]; return; }
        chmod(staging.fileSystemRepresentation, 0600);
        [NSFileManager.defaultManager setAttributes:@{NSFileProtectionKey:NSFileProtectionCompleteUntilFirstUserAuthentication} ofItemAtPath:staging error:nil];
        NSString *extension = video ? (url.pathExtension.length ? url.pathExtension : @"mov") : @"jpg";
        NSString *filename = [NSString stringWithFormat:@"%@.%@", NSUUID.UUID.UUIDString, extension];
        NSString *destination = PLWMediaPath(filename);
        NSDictionary *attrs = [NSFileManager.defaultManager attributesOfItemAtPath:staging error:nil];
        unsigned long long limit = video ? 512ULL*1024*1024 : 100ULL*1024*1024;
        if ([attrs fileSize] > limit) {
            [NSFileManager.defaultManager removeItemAtPath:staging error:nil];
            [self finishImport:nil slot:slot error:@"素材太大：视频上限 512 MB，照片上限 100 MB。"]; return;
        }
        if (video) {
            AVURLAsset *asset = [AVURLAsset URLAssetWithURL:[NSURL fileURLWithPath:staging] options:nil];
            [asset loadValuesAsynchronouslyForKeys:@[@"playable", @"tracks"] completionHandler:^{
                BOOL valid = [asset statusOfValueForKey:@"playable" error:nil] == AVKeyValueStatusLoaded &&
                    asset.playable && [asset tracksWithMediaType:AVMediaTypeVideo].count;
                NSError *moveError = nil;
                BOOL moved = valid && [NSFileManager.defaultManager moveItemAtPath:staging toPath:destination error:&moveError];
                if (!moved) [NSFileManager.defaultManager removeItemAtPath:staging error:nil];
                [self finishImport:moved ? @{@"file":filename, @"kind":@"video", @"name":provider.suggestedName ?: @"视频"} : nil
                    slot:slot error:moved ? nil : (moveError.localizedDescription ?: @"视频无法播放，建议先转成 H.264 MP4。")];
            }];
        } else {
            CGImageSourceRef source = CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:staging], NULL);
            CGImageRef image = source ? CGImageSourceCreateThumbnailAtIndex(source, 0, (__bridge CFDictionaryRef)@{
                (id)kCGImageSourceCreateThumbnailFromImageAlways:@YES,
                (id)kCGImageSourceCreateThumbnailWithTransform:@YES,
                (id)kCGImageSourceThumbnailMaxPixelSize:@2560}) : NULL;
            if (source) CFRelease(source);
            NSData *jpeg = image ? UIImageJPEGRepresentation([UIImage imageWithCGImage:image], 0.92) : nil;
            if (image) CGImageRelease(image);
            BOOL saved = jpeg && [jpeg writeToFile:destination options:NSDataWritingAtomic error:nil];
            [NSFileManager.defaultManager removeItemAtPath:staging error:nil];
            [self finishImport:saved ? @{@"file":filename, @"kind":@"photo", @"name":provider.suggestedName ?: @"照片"} : nil
                slot:slot error:saved ? nil : @"无法解码图片或写入文件。"];
        }
    }];
}
- (void)finishImport:(NSDictionary *)selection slot:(NSString *)slot error:(NSString *)error {
    dispatch_async(dispatch_get_main_queue(), ^{
        self.importing = NO; self.navigationItem.prompt = nil;
        if (!selection) { [self message:error ?: @"导入失败，保留原选择。"]; return; }
        NSString *path = PLWMediaPath(selection[@"file"]);
        chmod(path.fileSystemRepresentation, 0600);
        [NSFileManager.defaultManager setAttributes:@{NSFileProtectionKey:NSFileProtectionCompleteUntilFirstUserAuthentication}
            ofItemAtPath:path error:nil];
        NSMutableDictionary *p = [PLWReadPrefs() mutableCopy];
        NSString *old = PLWMediaPath(p[slot][@"file"]);
        p[slot] = selection;
        if (!PLWWritePrefs(p)) {
            [NSFileManager.defaultManager removeItemAtPath:path error:nil];
            [self message:@"无法保存设置，保留原选择。"]; return;
        }
        if (old && ![old isEqual:path]) [NSFileManager.defaultManager removeItemAtPath:old error:nil];
        [self reloadSpecifiers];
        [self message:@"已导入到持久目录。请确认总开关和此屏开关已开启。"];
    });
}
@end
