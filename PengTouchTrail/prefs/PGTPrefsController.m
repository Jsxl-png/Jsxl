#import "PGTPrefsController.h"
#import "PGTPrefsSupport.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <PhotosUI/PhotosUI.h>
#import <math.h>

static const NSUInteger PGTGIFLibraryVisibleRows = 6;
static const NSUInteger PGTGIFThumbnailOutstandingLimit = PGTGIFLibraryVisibleRows + 1;

static UILabel *PGTLabel(NSString *text, UIFontTextStyle style) {
    UILabel *label = UILabel.new; label.text = text; label.font = [UIFont preferredFontForTextStyle:style]; label.adjustsFontForContentSizeCategory = YES; label.numberOfLines = 0; return label;
}
static UIStackView *PGTStack(NSArray<UIView *> *views, UILayoutConstraintAxis axis) {
    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:views]; stack.axis = axis; stack.spacing = 12; return stack;
}
static UIStackView *PGTCard(NSArray<UIView *> *views) {
    UIStackView *card = PGTStack(views, UILayoutConstraintAxisVertical); card.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor; card.layer.cornerRadius = 24; card.layoutMargins = UIEdgeInsetsMake(18,18,18,18); card.layoutMarginsRelativeArrangement = YES; return card;
}
static NSString *PGTTrimmedMediaName(NSString *name) {
    if (![name isKindOfClass:NSString.class] || [name rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location != NSNotFound) return nil;
    NSString *trimmed = [name stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (trimmed.length == 0 || trimmed.length > 120 || [trimmed rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location != NSNotFound) return nil;
    return trimmed;
}
static UIButton *PGTAction(NSString *title, void (^handler)(void)) {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    UIButtonConfiguration *configuration = UIButtonConfiguration.plainButtonConfiguration;
    configuration.title = title; configuration.baseForegroundColor = PGTPurple(); configuration.contentInsets = NSDirectionalEdgeInsetsMake(8,4,8,4); button.configuration = configuration;
    button.titleLabel.adjustsFontForContentSizeCategory = YES;
    [button addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) { (void)action; handler(); }] forControlEvents:UIControlEventPrimaryActionTriggered];
    [button.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
    return button;
}
static UIStackView *PGTRow(UIView *left, UIView *right) {
    UIStackView *row = PGTStack(@[left,right], UILayoutConstraintAxisHorizontal); row.alignment = UIStackViewAlignmentCenter;
    [right setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [right setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal]; return row;
}
static void PGTError(UIViewController *controller, NSError *error) {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:PGTText(@"未能完成操作",@"Unable to complete") message:error.localizedDescription preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:PGTText(@"好",@"OK") style:UIAlertActionStyleDefault handler:nil]]; [controller presentViewController:alert animated:YES completion:nil];
}

@interface PGTBlacklistController : UITableViewController
@property(nonatomic) NSArray<NSString *> *identifiers;
@end
@implementation PGTBlacklistController
- (void)viewDidLoad {
    [super viewDidLoad]; self.title = PGTText(@"应用黑名单",@"App blacklist");
    self.identifiers = [PGTPreferences value:@"Blacklist"]; self.tableView.backgroundColor = UIColor.systemGroupedBackgroundColor;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd target:self action:@selector(addIdentifier)];
}
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { (void)tableView; (void)section; return (NSInteger)self.identifiers.count; }
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"app"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"app"];
    cell.textLabel.text = self.identifiers[(NSUInteger)indexPath.row]; cell.textLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody]; cell.textLabel.adjustsFontForContentSizeCategory = YES; cell.textLabel.numberOfLines = 0; cell.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor; return cell;
}
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    (void)tableView; (void)section;
    return PGTText(@"点 + 手动添加 bundle ID（例 com.apple.mobilesafari），左滑移除。不枚举已安装应用。前台 App 与桌面屏蔽边界由主运行时实现，需真机验证。",@"Use + to enter a bundle ID (e.g. com.apple.mobilesafari); swipe to remove. Installed apps are not enumerated. Foreground-app and Home Screen exclusion must be enforced by the runtime and tested on a device.");
}
- (void)addIdentifier {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:PGTText(@"添加 bundle ID",@"Add bundle ID") message:PGTText(@"请输入准确的应用标识，不是显示名称。",@"Enter the exact identifier, not the app display name.") preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) { field.placeholder = @"com.example.app"; field.autocapitalizationType = UITextAutocapitalizationTypeNone; field.autocorrectionType = UITextAutocorrectionTypeNo; field.keyboardType = UIKeyboardTypeASCIICapable; }];
    __weak typeof(self) weak = self;
    [alert addAction:[UIAlertAction actionWithTitle:PGTText(@"添加",@"Add") style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        typeof(self) self = weak; if (!self) return;
        NSString *identifier = [alert.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        NSMutableArray *items = [[PGTPreferences value:@"Blacklist"] mutableCopy];
        if (![PGTPreferences validBundleID:identifier] || [items containsObject:identifier]) { PGTError(self,[NSError errorWithDomain:PGTDomain code:2 userInfo:@{NSLocalizedDescriptionKey:PGTText(@"标识无效或已存在。",@"Invalid or duplicate bundle ID.")}]); return; }
        [items addObject:identifier]; NSError *error;
        if (![PGTPreferences patch:@{@"Blacklist":items} error:&error]) { PGTError(self,error); return; }
        self.identifiers = items; [self.tableView reloadData];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:PGTText(@"取消",@"Cancel") style:UIAlertActionStyleCancel handler:nil]]; [self presentViewController:alert animated:YES completion:nil];
}
- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle != UITableViewCellEditingStyleDelete) return;
    NSString *identifier = self.identifiers[(NSUInteger)indexPath.row];
    NSMutableArray *items = [[PGTPreferences value:@"Blacklist"] mutableCopy]; [items removeObject:identifier]; NSError *error;
    if (![PGTPreferences patch:@{@"Blacklist":items} error:&error]) { PGTError(self,error); return; }
    self.identifiers = items; [tableView reloadData];
}
@end

@interface PGTLocalScrollView : UIScrollView
@property(nonatomic,weak) UIView *drawingArea;
@end
@implementation PGTLocalScrollView
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)recognizer {
    if (recognizer == self.panGestureRecognizer && [self.drawingArea pointInside:[recognizer locationInView:self.drawingArea] withEvent:nil]) return NO;
    return [super gestureRecognizerShouldBegin:recognizer];
}
@end

@interface PGTPrefsController () <UIDocumentPickerDelegate, PHPickerViewControllerDelegate, UIColorPickerViewControllerDelegate, UITableViewDataSource, UITableViewDelegate>
@property(nonatomic) PGTLocalScrollView *scroll;
@property(nonatomic) UIStackView *content;
@property(nonatomic) PGTPreviewView *preview;
@property(nonatomic) UILabel *status;
@property(nonatomic) UITableView *gifList;
@property(nonatomic) UILabel *gifEmptyLabel;
@property(nonatomic) NSLayoutConstraint *gifListHeight;
@property(nonatomic) NSArray<NSDictionary *> *gifItems;
@property(nonatomic) NSCache<NSString *, UIImage *> *gifThumbnailCache;
@property(nonatomic) NSMutableArray<NSString *> *gifThumbnailPendingIDs;
@property(nonatomic) NSMutableSet<NSString *> *gifThumbnailOutstandingIDs;
@property(nonatomic) BOOL gifThumbnailWorkActive;
@property(nonatomic) UIButton *pauseButton;
@property(nonatomic) UIButton *blacklistButton;
@property(nonatomic) NSMutableDictionary<NSString *, UISwitch *> *switches;
@property(nonatomic) NSMutableDictionary<NSString *, UILabel *> *valueLabels;
@property(nonatomic) NSMutableDictionary<NSString *, UISlider *> *sliders;
@property(nonatomic) NSMutableArray<UIButton *> *styleButtons;
@property(nonatomic) NSMutableArray<UIButton *> *colorButtons;
@property(nonatomic) UISegmentedControl *position;
@property(nonatomic) BOOL importing;
@property(nonatomic) NSString *pendingGIFSelectionID;
@property(nonatomic) NSUInteger pendingGIFSelectionGeneration;
@property(nonatomic) BOOL gifSelectionValidationActive;
@property(nonatomic) NSUInteger importGeneration;
@property(atomic) NSUInteger selectionGeneration;
@property(nonatomic) NSUInteger pendingStyleSlotGeneration;
@property(nonatomic) NSMutableDictionary<NSString *, id> *pendingStyleSlotOverrides;
@property(nonatomic) UIViewController *importPicker;
@property(nonatomic) BOOL importPickerDismissalCompleted;
@property(nonatomic) BOOL importResultReady;
@property(nonatomic) NSDictionary *pendingImportItem;
@property(nonatomic) NSError *pendingImportError;
@property(nonatomic) UIButton *customColorButton;
@property(nonatomic) UIButton *addGIFButton;
@property(nonatomic) NSDictionary *gifListState;
@end
@implementation PGTPrefsController
- (void)viewDidLoad {
    [super viewDidLoad]; self.title = @"鹏の触摸轨迹";
    self.view.tintColor = PGTPurple();
    self.gifThumbnailCache = NSCache.new; self.gifThumbnailCache.totalCostLimit = 2 * 1024 * 1024; self.gifThumbnailCache.countLimit = PGTGIFLibraryVisibleRows * 2;
    self.gifThumbnailPendingIDs = NSMutableArray.new; self.gifThumbnailOutstandingIDs = NSMutableSet.new;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(captureChanged:) name:UIScreenCapturedDidChangeNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(captureChanged:) name:UIApplicationDidBecomeActiveNotification object:nil];
    [self build];
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; [PGTPreferences reload]; [self refresh]; }
- (void)captureChanged:(NSNotification *)notification { (void)notification; [PGTPreferences reload]; [self refresh]; }
- (BOOL)save:(NSDictionary *)values {
    if (values[@"GIFSelected"] || values[@"Style"]) {
        self.selectionGeneration++;
        self.pendingGIFSelectionID = nil;
        self.pendingStyleSlotGeneration = 0;
        self.pendingStyleSlotOverrides = nil;
    }
    NSError *error; BOOL ok = [PGTPreferences patch:values error:&error];
    if (!ok) PGTError(self,error);
    if (ok) {
        if (self.pendingStyleSlotGeneration && self.pendingStyleSlotGeneration == self.selectionGeneration) {
            // A slow saved-media validation must not undo a later preset/slider.
            for (NSString *key in @[@"GIFSize",@"GIFSpeed",@"Position",@"GestureCaptions",@"HideTouchCircle",@"TrailColor",@"Multicolor",@"TrailDuration",@"LineWidth",@"Opacity",@"MaterialOpacity"]) {
                if (values[key]) self.pendingStyleSlotOverrides[key] = values[key];
            }
        }
        [PGTPreferences reload];
    }
    [self refresh]; return ok;
}
- (void)selectGlobalStyle:(NSString *)style {
    if (![style isKindOfClass:NSString.class] || !style.length) return;
    // The four buttons sit below the local preview, but Style is a shared
    // CurrentUser/AnyHost preference consumed by SpringBoard through notify.
    // Persist it first; preview refresh is only the immediate local reflection.
    [self save:@{@"Style":style}];
}
- (UIView *)toggle:(NSString *)key title:(NSString *)title {
    UISwitch *toggle = UISwitch.new; toggle.onTintColor = PGTPurple(); toggle.accessibilityIdentifier = key; toggle.accessibilityLabel = title;
    [toggle addTarget:self action:@selector(toggleChanged:) forControlEvents:UIControlEventValueChanged]; self.switches[key] = toggle;
    return PGTRow(PGTLabel(title,UIFontTextStyleBody),toggle);
}
- (void)toggleChanged:(UISwitch *)sender { [self save:@{sender.accessibilityIdentifier:@(sender.on)}]; }
- (UIView *)slider:(NSString *)key title:(NSString *)title minimum:(float)minimum maximum:(float)maximum {
    UILabel *value = PGTLabel(@"",UIFontTextStyleSubheadline); value.textColor = UIColor.secondaryLabelColor; self.valueLabels[key] = value;
    UISlider *slider = UISlider.new; slider.minimumValue = minimum; slider.maximumValue = maximum; slider.minimumTrackTintColor = PGTPurple(); slider.accessibilityIdentifier = key; slider.accessibilityLabel = title;
    self.sliders[key] = slider;
    [slider addTarget:self action:@selector(sliderChanged:) forControlEvents:UIControlEventValueChanged];
    return PGTStack(@[PGTRow(PGTLabel(title,UIFontTextStyleBody),value),slider],UILayoutConstraintAxisVertical);
}
- (void)sliderChanged:(UISlider *)sender { [self save:@{sender.accessibilityIdentifier:@(sender.value)}]; }
- (void)build {
    CGPoint oldOffset = self.scroll ? self.scroll.contentOffset : CGPointZero;
    self.gifListState = nil;
    [self.scroll removeFromSuperview];
    self.switches = NSMutableDictionary.new; self.valueLabels = NSMutableDictionary.new; self.sliders = NSMutableDictionary.new; self.styleButtons = NSMutableArray.new; self.colorButtons = NSMutableArray.new;
    self.view.backgroundColor = UIColor.systemGroupedBackgroundColor;
    self.scroll = PGTLocalScrollView.new; self.scroll.translatesAutoresizingMaskIntoConstraints = NO; self.scroll.alwaysBounceVertical = YES; self.scroll.delaysContentTouches = NO; [self.view addSubview:self.scroll];
    self.content = PGTStack(@[],UILayoutConstraintAxisVertical); self.content.spacing = 20; self.content.translatesAutoresizingMaskIntoConstraints = NO; [self.scroll addSubview:self.content];
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide, *frame = self.scroll.frameLayoutGuide, *area = self.scroll.contentLayoutGuide;
    NSLayoutConstraint *preferredWidth = [self.content.widthAnchor constraintEqualToAnchor:frame.widthAnchor constant:-32]; preferredWidth.priority = 999;
    [NSLayoutConstraint activateConstraints:@[[self.scroll.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],[self.scroll.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],[self.scroll.topAnchor constraintEqualToAnchor:safe.topAnchor],[self.scroll.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor],[area.widthAnchor constraintEqualToAnchor:frame.widthAnchor],[self.content.centerXAnchor constraintEqualToAnchor:area.centerXAnchor],[self.content.topAnchor constraintEqualToAnchor:area.topAnchor constant:16],[self.content.bottomAnchor constraintEqualToAnchor:area.bottomAnchor constant:-28],[self.content.leadingAnchor constraintGreaterThanOrEqualToAnchor:area.leadingAnchor constant:16],[self.content.trailingAnchor constraintLessThanOrEqualToAnchor:area.trailingAnchor constant:-16],[self.content.widthAnchor constraintLessThanOrEqualToConstant:720],preferredWidth]];
    __weak typeof(self) weak = self;
    UIImageView *icon = [[UIImageView alloc] initWithImage:PGTAsset(@"icon")]; icon.contentMode = UIViewContentModeScaleAspectFit; icon.layer.cornerRadius = 14; icon.clipsToBounds = YES; [icon.widthAnchor constraintEqualToConstant:56].active = YES; [icon.heightAnchor constraintEqualToConstant:56].active = YES;
    UIStackView *brand = PGTStack(@[icon,PGTStack(@[PGTLabel(@"鹏の触摸轨迹",UIFontTextStyleHeadline),PGTLabel(@"Pgg · Touch Trail",UIFontTextStyleCaption1)],UILayoutConstraintAxisVertical)],UILayoutConstraintAxisHorizontal); brand.alignment = UIStackViewAlignmentCenter;
    UISwitch *enabled = UISwitch.new; enabled.onTintColor = PGTPurple(); enabled.accessibilityIdentifier = @"Enabled"; enabled.accessibilityLabel = PGTText(@"启用鹏の触摸轨迹",@"Enable Touch Trail"); [enabled addTarget:self action:@selector(toggleChanged:) forControlEvents:UIControlEventValueChanged]; self.switches[@"Enabled"] = enabled;
    UISegmentedControl *language = [[UISegmentedControl alloc] initWithItems:@[PGTText(@"跟系统",@"System"),@"中文",@"English"]]; language.selectedSegmentIndex = (NSInteger)[@[@"auto",@"zh",@"en"] indexOfObject:[PGTPreferences value:@"Language"]]; [language addTarget:self action:@selector(languageChanged:) forControlEvents:UIControlEventValueChanged]; language.accessibilityLabel = PGTText(@"界面语言",@"Interface language");
    self.blacklistButton = PGTAction(@"", ^{ typeof(self) self = weak; if (self) [self.navigationController pushViewController:[[PGTBlacklistController alloc] initWithStyle:UITableViewStyleInsetGrouped] animated:YES]; }); self.blacklistButton.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeading;
    self.pauseButton = PGTAction(@"", ^{ typeof(self) self = weak; if (self) [self save:@{@"Paused":@(![[PGTPreferences value:@"Paused"] boolValue])}]; });
    self.status = PGTLabel(@"",UIFontTextStyleFootnote); self.status.textColor = UIColor.secondaryLabelColor; self.status.accessibilityTraits = UIAccessibilityTraitUpdatesFrequently;
    UIButton *refresh = PGTAction(@"↻", ^{ [PGTPreferences reload]; [weak refresh]; }); refresh.accessibilityLabel = PGTText(@"刷新录屏检测状态",@"Refresh screen capture status");
    [self.content addArrangedSubview:PGTCard(@[PGTRow(brand,enabled),language,[self toggle:@"OnlyCaptured" title:PGTText(@"仅录屏或镜像时显示",@"Only show while recording or mirroring")],self.blacklistButton,self.pauseButton,PGTRow(self.status,refresh)])];
    UIButton *demo = PGTAction(PGTText(@"▷ 演示手势",@"▷ Demo"), ^{ [weak.preview demonstrate]; });
    [self.content addArrangedSubview:PGTRow(PGTLabel(PGTText(@"试画区",@"Try drawing"),UIFontTextStyleHeadline),demo)];
    self.preview = PGTPreviewView.new; [self.preview.heightAnchor constraintEqualToConstant:210].active = YES; self.scroll.drawingArea = self.preview; [self.content addArrangedSubview:self.preview];
    NSArray *styleIDs = @[@"focus",@"jellyfish",@"tiger",@"starlight"];
    NSArray *styleNames = @[PGTText(@"聚焦",@"Focus"),PGTText(@"水母",@"Jellyfish"),PGTText(@"小虎",@"Tiger"),PGTText(@"星光",@"Starlight")];
    for (NSUInteger i=0;i<styleIDs.count;i++) {
        NSString *style = styleIDs[i];
        UIButton *button = PGTAction(styleNames[i], ^{ [weak selectGlobalStyle:style]; }); button.accessibilityIdentifier = style;
        UIImage *image = PGTAsset(style); UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(42,42)];
        UIButtonConfiguration *config = button.configuration; config.image = [renderer imageWithActions:^(__unused UIGraphicsImageRendererContext *context) { [image drawInRect:CGRectMake(0,0,42,42)]; }]; config.imagePlacement = NSDirectionalRectEdgeTop; config.imagePadding = 8; config.contentInsets = NSDirectionalEdgeInsetsMake(12,0,12,0); button.configuration = config;
        button.layer.cornerRadius = 18; button.layer.borderWidth = 1; [self.styleButtons addObject:button];
    }
    UIStackView *styles = PGTStack(self.styleButtons,UILayoutConstraintAxisHorizontal); styles.distribution = UIStackViewDistributionFillEqually; styles.spacing = 6; [self.content addArrangedSubview:styles];
    self.addGIFButton = [UIButton buttonWithType:UIButtonTypeSystem];
    UIButtonConfiguration *importButtonConfiguration = UIButtonConfiguration.plainButtonConfiguration;
    importButtonConfiguration.title = PGTText(@"添加",@"Add"); importButtonConfiguration.baseForegroundColor = PGTPurple(); importButtonConfiguration.contentInsets = NSDirectionalEdgeInsetsMake(8,4,8,4);
    self.addGIFButton.configuration = importButtonConfiguration;
    [self.addGIFButton.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
    self.addGIFButton.menu = [UIMenu menuWithTitle:@"" children:@[
        [UIAction actionWithTitle:PGTText(@"从照片导入",@"From Photos") image:nil identifier:nil handler:^(__kindof UIAction *action) { (void)action; [weak beginImportFromPhotos]; }],
        [UIAction actionWithTitle:PGTText(@"从文件导入",@"From Files") image:nil identifier:nil handler:^(__kindof UIAction *action) { (void)action; [weak beginImportFromFiles]; }]
    ]];
    self.addGIFButton.showsMenuAsPrimaryAction = YES;
    UIButton *clearSelection = PGTAction(PGTText(@"清除本页选择",@"Clear page selection"), ^{ [weak clearSelectedGIF]; });
    clearSelection.accessibilityLabel = PGTText(@"清除当前素材选择，不删除素材",@"Clear the current media selection without deleting media");
    UIStackView *gifActions = PGTStack(@[self.addGIFButton,clearSelection],UILayoutConstraintAxisHorizontal); gifActions.spacing = 6;
    self.gifEmptyLabel = PGTLabel(PGTText(@"尚无素材，点“添加”从照片或文件导入。",@"No media yet. Add from Photos or Files."),UIFontTextStyleFootnote); self.gifEmptyLabel.textColor = UIColor.secondaryLabelColor;
    self.gifList = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain]; self.gifList.translatesAutoresizingMaskIntoConstraints = NO; self.gifList.backgroundColor = UIColor.clearColor; self.gifList.separatorColor = UIColor.separatorColor; self.gifList.separatorInset = UIEdgeInsetsMake(0,68,0,16); self.gifList.rowHeight = 64; self.gifList.estimatedRowHeight = 64; self.gifList.scrollEnabled = YES; self.gifList.dataSource = self; self.gifList.delegate = self; self.gifList.accessibilityLabel = PGTText(@"素材列表，向左轻扫可重命名或删除",@"Media library. Swipe left to rename or delete.");
    self.gifListHeight = [self.gifList.heightAnchor constraintEqualToConstant:0]; self.gifListHeight.active = YES;
    self.position = [[UISegmentedControl alloc] initWithItems:@[PGTText(@"触点上方",@"Above touch"),PGTText(@"触点居中",@"Centered")]]; self.position.accessibilityLabel = PGTText(@"素材位置",@"Artwork position"); [self.position addTarget:self action:@selector(positionChanged:) forControlEvents:UIControlEventValueChanged];
    UILabel *limits = PGTLabel(PGTText(@"照片 / 文件导入 GIF、PNG、JPEG、HEIC · 输入≤30 MB（30×1024×1024 字节）/ 静态图≤1200万像素。静态图自动缩至512；GIF≤512×512 / 120帧 / 1200万画布像素。合计最多50项。",@"Photos / Files: GIF, PNG, JPEG, HEIC · ≤30 MB input (30×1024×1024 bytes) / ≤12M still pixels. Stills resize to 512. GIF ≤512² / 120 frames / 12M canvas-pixels. 50 items total."),UIFontTextStyleCaption1); limits.textColor = UIColor.secondaryLabelColor;
    UIButton *scanMedia = PGTAction(PGTText(@"扫描已有素材",@"Scan existing media"), ^{ [weak recoverGIFs]; });
    scanMedia.accessibilityHint = PGTText(@"仅扫描可安全验证的素材，不会删除文件。",@"Scans only media that can be safely validated; no files are deleted.");
    [self.content addArrangedSubview:PGTCard(@[PGTRow(PGTLabel(PGTText(@"GIF / 图片素材库",@"GIF / image library"),UIFontTextStyleHeadline),gifActions),self.gifEmptyLabel,self.gifList,scanMedia,limits,[self slider:@"GIFSize" title:PGTText(@"素材大小",@"Artwork size") minimum:16 maximum:100],[self slider:@"GIFSpeed" title:PGTText(@"播放速度",@"Playback speed") minimum:.25 maximum:3],self.position])];
    UIButton *save = PGTAction(PGTText(@"保存当前样式",@"Save style"), ^{ [weak slotsSaving:YES]; });
    UIButton *load = PGTAction(PGTText(@"读取样式",@"Load style"), ^{ [weak slotsSaving:NO]; });
    UIStackView *presets = PGTStack(@[],UILayoutConstraintAxisHorizontal); presets.distribution = UIStackViewDistributionFillEqually; presets.spacing = 4;
    NSArray *presetNames = @[PGTText(@"教程",@"Tutorial"),PGTText(@"游戏",@"Gaming"),PGTText(@"极简",@"Minimal")];
    for (NSUInteger i=0;i<3;i++) [presets addArrangedSubview:PGTAction(presetNames[i], ^{ [weak applyPreset:i]; })];
    [self.content addArrangedSubview:PGTCard(@[PGTLabel(PGTText(@"场景预设",@"Scene presets"),UIFontTextStyleHeadline),PGTRow(save,load),presets])];
    [self.content addArrangedSubview:PGTCard(@[[self toggle:@"GestureCaptions" title:PGTText(@"手势字幕",@"Gesture captions")]])];
    UIStackView *colors = PGTStack(@[],UILayoutConstraintAxisHorizontal); colors.distribution = UIStackViewDistributionFillEqually; colors.spacing = 4;
    NSArray *colorIDs = @[@"theme",@"blue",@"orange",@"purple",@"teal",@"pink",@"slate"];
    NSArray *colorNames = @[PGTText(@"跟随主题",@"Theme"),PGTText(@"蓝",@"Blue"),PGTText(@"橙",@"Orange"),PGTText(@"紫",@"Purple"),PGTText(@"青",@"Teal"),PGTText(@"粉",@"Pink"),PGTText(@"灰蓝",@"Slate")];
    NSArray *swatches = @[PGTPurple(),UIColor.systemBlueColor,UIColor.systemOrangeColor,UIColor.systemPurpleColor,UIColor.systemTealColor,UIColor.systemPinkColor,[UIColor colorWithRed:.23 green:.34 blue:.4 alpha:1]];
    for (NSUInteger i=0;i<colorIDs.count;i++) {
        NSString *color = colorIDs[i]; UIButton *button = PGTAction(i == 0 ? @"◉" : @"", ^{ [weak save:@{@"TrailColor":color}]; });
        button.accessibilityIdentifier = color; button.accessibilityLabel = colorNames[i]; button.backgroundColor = swatches[i]; button.layer.cornerRadius = 16; button.layer.borderWidth = 3; [self.colorButtons addObject:button]; [colors addArrangedSubview:button];
    }
    UILabel *multicolorNote = PGTLabel(PGTText(@"同时触摸时，用不同颜色区分每根手指的触点和轨迹。保留原图案和 GIF 的颜色。",@"Use different colors for simultaneous fingers and trails. Artwork and GIF colors are preserved."),UIFontTextStyleFootnote); multicolorNote.textColor = UIColor.secondaryLabelColor;
    self.customColorButton = PGTAction(PGTText(@"自选颜色 · 网格 / 光谱 / 滑块",@"Custom color · grid / spectrum / sliders"), ^{ [weak chooseTrailColor]; });
    [self.content addArrangedSubview:PGTCard(@[PGTLabel(PGTText(@"轨迹颜色",@"Trail color"),UIFontTextStyleHeadline),colors,self.customColorButton,[self toggle:@"Multicolor" title:PGTText(@"多指分色",@"Multicolor fingers")],multicolorNote])];
    UILabel *ringNote = PGTLabel(PGTText(@"圆圈颜色跟随当前轨迹颜色；开启隐藏圆圈，关闭显示圆圈。",@"Ring color follows the current trail color; on hides the ring, off shows it."),UIFontTextStyleFootnote); ringNote.textColor = UIColor.secondaryLabelColor;
    [self.content addArrangedSubview:PGTCard(@[[self toggle:@"HideTouchCircle" title:PGTText(@"轨迹颜色跟随的圆圈",@"Trail-color touch ring")],ringNote,[self slider:@"TrailDuration" title:PGTText(@"拖尾时长",@"Trail duration") minimum:.05 maximum:2],[self slider:@"LineWidth" title:PGTText(@"线条粗细",@"Line width") minimum:.5 maximum:12],[self slider:@"Opacity" title:PGTText(@"轨迹不透明度",@"Trail opacity") minimum:0 maximum:1],[self slider:@"MaterialOpacity" title:PGTText(@"素材不透明度",@"Artwork opacity") minimum:0 maximum:1]])];
    UILabel *warning = PGTLabel(PGTText(@"触点可能暴露密码和解锁手势，请避开敏感输入。\n本页试画为独立演示；系统级运行时与黑名单边界需真机验证。\n原创设计 · 作者 Pgg",@"Touches may expose passwords and unlock gestures. Avoid sensitive input.\nThis page is a local demonstration; system runtime and blacklist boundaries require on-device testing.\nOriginal design · Pgg"),UIFontTextStyleFootnote); warning.textColor = UIColor.secondaryLabelColor; warning.textAlignment = NSTextAlignmentCenter; [self.content addArrangedSubview:warning];
    [self refresh]; [self.view layoutIfNeeded]; self.scroll.contentOffset = oldOffset;
}
- (void)languageChanged:(UISegmentedControl *)sender {
    if (sender.selectedSegmentIndex < 0 || sender.selectedSegmentIndex > 2) return;
    if ([self save:@{@"Language":@[@"auto",@"zh",@"en"][(NSUInteger)sender.selectedSegmentIndex]}]) [self build];
}
- (void)positionChanged:(UISegmentedControl *)sender { [self save:@{@"Position":sender.selectedSegmentIndex == 0 ? @"above" : @"center"}]; }
- (void)refresh {
    for (NSString *key in self.switches) self.switches[key].on = [[PGTPreferences value:key] boolValue];
    for (NSString *key in self.sliders) {
        double value = [[PGTPreferences value:key] doubleValue]; self.sliders[key].value = (float)value;
        NSString *text = [@[@"Opacity",@"MaterialOpacity"] containsObject:key] ? [NSString stringWithFormat:@"%.0f%%",value*100] : ([key isEqualToString:@"GIFSpeed"] ? [NSString stringWithFormat:@"%.2g×",value] : ([key isEqualToString:@"TrailDuration"] ? [NSString stringWithFormat:@"%.2f %@",value,PGTText(@"秒",@"s")] : [NSString stringWithFormat:@"%.1f pt",value]));
        self.valueLabels[key].text = text; self.sliders[key].accessibilityValue = text;
    }
    NSString *style = [PGTPreferences value:@"Style"], *color = [PGTPreferences value:@"TrailColor"];
    for (UIButton *button in self.styleButtons) { BOOL selected = [button.accessibilityIdentifier isEqualToString:style]; button.backgroundColor = selected ? [PGTPurple() colorWithAlphaComponent:.14] : UIColor.secondarySystemGroupedBackgroundColor; button.layer.borderColor = (selected ? PGTPurple() : UIColor.clearColor).CGColor; button.accessibilityTraits = UIAccessibilityTraitButton | (selected ? UIAccessibilityTraitSelected : 0); }
    for (UIButton *button in self.colorButtons) { BOOL selected = [button.accessibilityIdentifier isEqualToString:color]; button.layer.borderColor = (selected ? UIColor.labelColor : UIColor.clearColor).CGColor; button.accessibilityTraits = UIAccessibilityTraitButton | (selected ? UIAccessibilityTraitSelected : 0); }
    self.customColorButton.tintColor = PGTTrailColor(color);
    self.customColorButton.accessibilityValue = color;
    UIGraphicsImageRenderer *colorRenderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(20,20)];
    UIColor *currentColor = PGTTrailColor(color);
    UIImage *colorChip = [colorRenderer imageWithActions:^(__unused UIGraphicsImageRendererContext *context) { [currentColor setFill]; [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(1,1,18,18)] fill]; }];
    UIButtonConfiguration *colorConfiguration = self.customColorButton.configuration; colorConfiguration.image = colorChip; colorConfiguration.imagePlacement = NSDirectionalRectEdgeLeading; colorConfiguration.imagePadding = 8; self.customColorButton.configuration = colorConfiguration;
    self.position.selectedSegmentIndex = [[PGTPreferences value:@"Position"] isEqualToString:@"above"] ? 0 : 1;
    NSString *pause = [[PGTPreferences value:@"Paused"] boolValue] ? PGTText(@"▶ 恢复标注",@"▶ Resume annotations") : PGTText(@"Ⅱ 暂停标注",@"Ⅱ Pause annotations"); [self.pauseButton setTitle:pause forState:UIControlStateNormal];
    NSUInteger count = [[PGTPreferences value:@"Blacklist"] count]; [self.blacklistButton setTitle:[NSString stringWithFormat:PGTText(@"应用黑名单 · %lu 项  ›",@"App blacklist · %lu items  ›"),(unsigned long)count] forState:UIControlStateNormal];
    UIScreen *screen = self.view.window.screen ?: UIScreen.mainScreen;
    self.status.text = screen.isCaptured ? PGTText(@"录屏检测：正在录屏或镜像\n运行时需真机验证",@"Capture detected: recording or mirroring\nRuntime requires device testing") : PGTText(@"录屏检测：未检测到录屏或镜像\n运行时需真机验证",@"Capture: no recording or mirroring detected\nRuntime requires device testing");
    [self.preview refresh]; [self refreshGIFList];
}
- (NSDictionary *)liveGIFItemForID:(NSString *)identifier error:(NSError **)error {
    if (![PGTPreferences validUUID:identifier]) {
        if (error) *error = [NSError errorWithDomain:PGTDomain code:17 userInfo:@{NSLocalizedDescriptionKey:PGTText(@"素材行已过期或身份无效，请刷新后重试。",@"This media row is stale or has an invalid identity. Refresh and retry.")}];
        return nil;
    }
    NSDictionary *match = nil; NSUInteger matches = 0;
    for (NSDictionary *item in [PGTPreferences value:@"GIFItems"]) {
        if ([item[@"id"] caseInsensitiveCompare:identifier] == NSOrderedSame) { match = item; matches++; }
    }
    if (matches != 1) {
        if (error) *error = [NSError errorWithDomain:PGTDomain code:18 userInfo:@{NSLocalizedDescriptionKey:PGTText(@"素材已变更或身份不唯一，未执行操作。请刷新列表后重试。",@"Media changed or its identity is ambiguous; no action was performed. Refresh and retry.")}];
        return nil;
    }
    return match;
}
- (void)refreshGIFList {
    NSDictionary *state = @{@"items":[PGTPreferences value:@"GIFItems"],@"selected":[PGTPreferences value:@"GIFSelected"],@"style":[PGTPreferences value:@"Style"],@"language":[PGTPreferences value:@"Language"]};
    if ([state isEqual:self.gifListState]) return;
    if (self.gifListState && ![self.gifListState[@"selected"] isEqual:state[@"selected"]]) self.selectionGeneration++;
    self.gifListState = state; self.gifItems = state[@"items"] ?: @[];
    self.gifEmptyLabel.hidden = self.gifItems.count != 0;
    self.gifListHeight.constant = MIN(self.gifItems.count, PGTGIFLibraryVisibleRows) * 64.0;
    [self.gifList reloadData];
}
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    (void)tableView; (void)section; return (NSInteger)self.gifItems.count;
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"media"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"media"];
    NSDictionary *item = self.gifItems[(NSUInteger)indexPath.row]; NSString *identifier = item[@"id"];
    NSString *selectedFilename = self.gifListState[@"selected"];
    NSString *selectedID = [selectedFilename stringByDeletingPathExtension];
    BOOL selected = [selectedID caseInsensitiveCompare:identifier] == NSOrderedSame && [self.gifListState[@"style"] isEqualToString:@"gif"];
    NSString *extension = selected ? selectedFilename.pathExtension.uppercaseString : nil;
    cell.textLabel.text = item[@"name"]; cell.textLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody]; cell.textLabel.adjustsFontForContentSizeCategory = YES;
    cell.detailTextLabel.text = selected ? PGTText(@"已选中使用",@"In use") : (extension.length ? extension : PGTText(@"图片 / GIF 素材",@"Media")); cell.detailTextLabel.textColor = UIColor.secondaryLabelColor;
    cell.imageView.accessibilityIdentifier = identifier;
    cell.imageView.image = [self.gifThumbnailCache objectForKey:identifier] ?: [UIImage systemImageNamed:@"photo"];
    cell.imageView.contentMode = UIViewContentModeScaleAspectFit; cell.imageView.layer.cornerRadius = 7; cell.imageView.clipsToBounds = YES;
    cell.accessoryType = selected ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    cell.accessibilityTraits = UIAccessibilityTraitButton | (selected ? UIAccessibilityTraitSelected : 0);
    cell.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor; cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    [self requestGIFThumbnailForID:identifier];
    return cell;
}
- (void)requestGIFThumbnailForID:(NSString *)identifier {
    if (![identifier isKindOfClass:NSString.class]) return;
    if ([self.gifThumbnailCache objectForKey:identifier] || [self.gifThumbnailOutstandingIDs containsObject:identifier] || self.gifThumbnailOutstandingIDs.count >= PGTGIFThumbnailOutstandingLimit) return;
    [self.gifThumbnailOutstandingIDs addObject:identifier]; [self.gifThumbnailPendingIDs addObject:identifier];
    [self startNextGIFThumbnail];
}
- (void)startNextGIFThumbnail {
    if (self.gifThumbnailWorkActive || self.gifThumbnailPendingIDs.count == 0) return;
    NSString *identifier = self.gifThumbnailPendingIDs.firstObject;
    [self.gifThumbnailPendingIDs removeObjectAtIndex:0]; self.gifThumbnailWorkActive = YES;
    __weak typeof(self) weakSelf = self;
    // One shared serial worker; outstanding requests are capped to the visible window.
    dispatch_async(PGTMediaWorkQueue(), ^{
        UIImage *image = nil;
        @autoreleasepool { image = [PGTGIFStore thumbnailForID:identifier]; }
        dispatch_async(dispatch_get_main_queue(), ^{
            typeof(self) self = weakSelf; if (!self) return;
            if (image) [self.gifThumbnailCache setObject:image forKey:identifier cost:88 * 88 * 4];
            for (UITableViewCell *visibleCell in self.gifList.visibleCells) {
                if ([visibleCell.imageView.accessibilityIdentifier isEqualToString:identifier]) {
                    if (image) visibleCell.imageView.image = image;
                    break;
                }
            }
            [self.gifThumbnailOutstandingIDs removeObject:identifier]; self.gifThumbnailWorkActive = NO;
            [self startNextGIFThumbnail];
        });
    });
}
- (void)startPendingGIFSelectionValidation {
    if (self.gifSelectionValidationActive || !self.pendingGIFSelectionID.length) return;
    NSString *identifier = self.pendingGIFSelectionID; NSUInteger generation = self.pendingGIFSelectionGeneration;
    self.pendingGIFSelectionID = nil; self.gifSelectionValidationActive = YES;
    __weak typeof(self) weakSelf = self;
    dispatch_async(PGTMediaWorkQueue(), ^{
        typeof(self) workerSelf = weakSelf; NSString *filename = nil;
        if (workerSelf && generation == workerSelf.selectionGeneration) filename = [PGTGIFStore filenameForID:identifier];
        dispatch_async(dispatch_get_main_queue(), ^{
            typeof(self) self = weakSelf; if (!self) return;
            self.gifSelectionValidationActive = NO;
            if (generation == self.selectionGeneration && self.viewIfLoaded.window) {
                if (!filename) {
                    PGTError(self,[NSError errorWithDomain:PGTDomain code:3 userInfo:@{@"NSLocalizedDescriptionKey":PGTText(@"素材缺失或文件身份不明确，未更改当前选择。",@"Media is missing or ambiguous; the current selection was not changed.")}]);
                } else {
                    NSError *error; NSDictionary *item = [self liveGIFItemForID:identifier error:&error];
                    if (!item) PGTError(self,error);
                    else [self save:@{@"GIFSelected":filename,@"Style":@"gif"}];
                }
            }
            [self startPendingGIFSelectionValidation];
        });
    });
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (self.importing || indexPath.row < 0 || (NSUInteger)indexPath.row >= self.gifItems.count) return;
    NSString *identifier = [self.gifItems[(NSUInteger)indexPath.row][@"id"] copy];
    NSUInteger generation = ++self.selectionGeneration;
    self.pendingGIFSelectionID = identifier; self.pendingGIFSelectionGeneration = generation;
    [self startPendingGIFSelectionValidation];

}
- (UISwipeActionsConfiguration *)tableView:(UITableView *)tableView trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)indexPath {
    (void)tableView;
    if (indexPath.row < 0 || (NSUInteger)indexPath.row >= self.gifItems.count) return nil;
    NSUInteger generation = self.importGeneration;
    NSString *identifier = self.gifItems[(NSUInteger)indexPath.row][@"id"];
    __weak typeof(self) weak = self;
    UIContextualAction *delete = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive title:PGTText(@"删除",@"Delete") handler:^(__kindof UIContextualAction *action, __kindof UIView *sourceView, void (^completionHandler)(BOOL)) {
        (void)action; (void)sourceView; typeof(self) self = weak; completionHandler(YES); dispatch_async(dispatch_get_main_queue(), ^{ if (self && self.importGeneration == generation) [self confirmDeleteGIF:identifier]; });
    }];
    delete.image = [UIImage systemImageNamed:@"trash"];
    UIContextualAction *rename = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleNormal title:PGTText(@"重命名",@"Rename") handler:^(__kindof UIContextualAction *action, __kindof UIView *sourceView, void (^completionHandler)(BOOL)) {
        (void)action; (void)sourceView; typeof(self) self = weak; completionHandler(YES); dispatch_async(dispatch_get_main_queue(), ^{ if (self && self.importGeneration == generation) [self renameGIFWithID:identifier]; });
    }];
    rename.image = [UIImage systemImageNamed:@"pencil"]; rename.backgroundColor = PGTPurple();
    UISwipeActionsConfiguration *configuration = [UISwipeActionsConfiguration configurationWithActions:@[delete,rename]];
    configuration.performsFirstActionWithFullSwipe = NO;
    return configuration;
}
- (void)renameGIFWithID:(NSString *)identifier {
    if (self.importing || self.presentedViewController || !self.viewIfLoaded.window) return;
    NSUInteger generation = self.importGeneration;
    NSError *lookupError; NSDictionary *item = [self liveGIFItemForID:identifier error:&lookupError];
    if (!item) { PGTError(self,lookupError); return; }
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:PGTText(@"重命名素材",@"Rename media") message:PGTText(@"仅修改素材库显示名称，不会重命名文件。最多120个 UTF-16 单元，不可含控制字符。",@"Changes only the library display name; the file is never renamed. Up to 120 UTF-16 code units; control characters are not allowed.") preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) { field.text = item[@"name"]; field.clearButtonMode = UITextFieldViewModeWhileEditing; field.autocorrectionType = UITextAutocorrectionTypeNo; field.accessibilityLabel = PGTText(@"素材显示名称",@"Media display name"); }];
    __weak typeof(self) weak = self;
    [alert addAction:[UIAlertAction actionWithTitle:PGTText(@"保存",@"Save") style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        typeof(self) self = weak; if (!self || self.importing || generation != self.importGeneration || !self.viewIfLoaded.window) return;
        NSString *name = PGTTrimmedMediaName(alert.textFields.firstObject.text);
        if (!name) { PGTError(self,[NSError errorWithDomain:PGTDomain code:19 userInfo:@{NSLocalizedDescriptionKey:PGTText(@"名称去除首尾空白后不能为空，最多120个 UTF-16 单元，且不能包含控制字符。",@"Name must be nonempty after trimming, at most 120 UTF-16 code units, and contain no control characters.")}]); return; }
        NSError *error; NSDictionary *current = [self liveGIFItemForID:identifier error:&error];
        if (!current) { PGTError(self,error); return; }
        NSMutableArray *items = [[PGTPreferences value:@"GIFItems"] mutableCopy]; NSUInteger target = NSNotFound;
        for (NSUInteger i=0;i<items.count;i++) if ([items[i][@"id"] caseInsensitiveCompare:current[@"id"]] == NSOrderedSame) { if (target != NSNotFound) { target = NSNotFound; break; } target = i; }
        if (target == NSNotFound) { PGTError(self,[NSError errorWithDomain:PGTDomain code:18 userInfo:@{NSLocalizedDescriptionKey:PGTText(@"素材列表已变更，未执行重命名。",@"The media list changed; rename was not applied.")}]); return; }
        items[target] = @{@"id":current[@"id"],@"name":name};
        // GIFSelected and the UUID-backed filename are deliberately untouched.
        if (![PGTPreferences patch:@{@"GIFItems":items} error:&error]) { PGTError(self,error); return; }
        [self refresh];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:PGTText(@"取消",@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)setImportBusy:(BOOL)busy {
    self.importing = busy; self.addGIFButton.enabled = !busy;
    UIButtonConfiguration *configuration = self.addGIFButton.configuration;
    configuration.title = busy ? PGTText(@"处理中…",@"Processing…") : PGTText(@"添加",@"Add");
    self.addGIFButton.configuration = configuration;
}
- (void)discardPendingImportResult {
    if (self.pendingImportItem) [PGTGIFStore deleteID:self.pendingImportItem[@"id"] error:NULL];
    self.pendingImportItem = nil; self.pendingImportError = nil;
    self.importResultReady = NO; self.importPickerDismissalCompleted = NO;
}
- (void)invalidateImport {
    self.importGeneration++;
    self.importPicker = nil;
    [self discardPendingImportResult];
    [self setImportBusy:NO];
}
- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    if (self.isMovingFromParentViewController || self.isBeingDismissed || self.navigationController.isBeingDismissed) [self invalidateImport];
}
- (void)publishImportedItem:(NSDictionary *)item filename:(NSString *)filename generation:(NSUInteger)generation {
    if (generation != self.importGeneration || !self.viewIfLoaded.window) {
        if (item) [PGTGIFStore deleteID:item[@"id"] error:NULL];
        if (generation == self.importGeneration) [self setImportBusy:NO];
        return;
    }
    [self setImportBusy:NO];
    NSMutableArray *items = [[PGTPreferences value:@"GIFItems"] mutableCopy];
    if (items.count >= 50 || !filename) { [PGTGIFStore deleteID:item[@"id"] error:NULL]; return; }
    [items addObject:item]; NSError *saveError; self.selectionGeneration++;
    if (![PGTPreferences patch:@{@"GIFItems":items,@"GIFSelected":filename,@"Style":@"gif"} error:&saveError]) {
        BOOL confirmed = [saveError.userInfo[PGTRollbackConfirmedKey] boolValue];
        NSError *cleanupError; BOOL cleaned = confirmed && [PGTGIFStore deleteID:item[@"id"] error:&cleanupError];
        NSString *message = cleaned ? PGTText(@"导入未保存，已确认恢复原偏好并清理本次新文件。",@"Import was not saved. Original preferences restored; new file cleaned up.") : PGTText(@"导入保存未确认，新素材字节已保留，未自动清理。请勿重复导入；稍后重试或联系支持。",@"Import save was not confirmed. Media bytes were preserved without automatic cleanup. Do not re-import; retry later or contact support.");
        [self refresh]; PGTError(self,[NSError errorWithDomain:PGTDomain code:12 userInfo:@{NSLocalizedDescriptionKey:message,NSUnderlyingErrorKey:saveError}]); return;
    }
    [self refresh];
}
- (void)finishImport:(NSDictionary *)item error:(NSError *)error generation:(NSUInteger)generation {
    // Import normalization already happened off-main. Resolve the managed
    // filename on the shared serial media queue so the final safety scan cannot
    // block Settings' main thread with a large file read.
    if (generation != self.importGeneration || !self.viewIfLoaded.window) {
        if (item) [PGTGIFStore deleteID:item[@"id"] error:NULL];
        if (generation == self.importGeneration) [self setImportBusy:NO];
        return;
    }
    self.importPicker = nil;
    if (!item) { [self setImportBusy:NO]; if (error) PGTError(self,error); return; }
    NSString *identifier = [item[@"id"] copy];
    __weak typeof(self) weakSelf = self;
    dispatch_async(PGTMediaWorkQueue(), ^{
        @autoreleasepool {
            NSString *filename = [PGTGIFStore filenameForID:identifier];
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(weakSelf) self = weakSelf;
                if (!self) { [PGTGIFStore deleteID:item[@"id"] error:NULL]; return; }
                [self publishImportedItem:item filename:filename generation:generation];
            });
        }
    });
}
- (void)finishImportWhenReady:(NSUInteger)generation {
    if (generation != self.importGeneration || !self.importResultReady || !self.importPickerDismissalCompleted) return;
    NSDictionary *item = self.pendingImportItem; NSError *error = self.pendingImportError;
    self.pendingImportItem = nil; self.pendingImportError = nil;
    self.importResultReady = NO; self.importPickerDismissalCompleted = NO; self.importPicker = nil;
    [self finishImport:item error:error generation:generation];
}
- (void)recordImportResult:(NSDictionary *)item error:(NSError *)error generation:(NSUInteger)generation {
    if (generation != self.importGeneration) { if (item) [PGTGIFStore deleteID:item[@"id"] error:NULL]; return; }
    if (self.importResultReady) { if (item) [PGTGIFStore deleteID:item[@"id"] error:NULL]; return; }
    if (!item && !error) error = [NSError errorWithDomain:PGTDomain code:16 userInfo:@{NSLocalizedDescriptionKey:PGTText(@"未能读取所选图像。",@"The selected image could not be read.")}];
    self.pendingImportItem = item; self.pendingImportError = error; self.importResultReady = YES;
    [self finishImportWhenReady:generation];
}
- (void)completeImportPickerDismissal:(NSUInteger)generation {
    if (generation != self.importGeneration) return;
    self.importPickerDismissalCompleted = YES;
    [self finishImportWhenReady:generation];
}
- (void)waitForPickerDismissal:(UIViewController *)picker completion:(dispatch_block_t)completion attempts:(NSUInteger)attempts {
    if (!picker.isBeingDismissed) { completion(); return; }
    // If UIKit does not expose a transition coordinator, wait for dismissal to
    // settle instead of racing a second modal presentation into its animation.
    if (attempts >= 100) { [self invalidateImport]; return; }
    __weak typeof(self) weakSelf = self; __weak UIViewController *weakPicker = picker;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(20 * NSEC_PER_MSEC)), dispatch_get_main_queue(), ^{
        typeof(self) self = weakSelf; UIViewController *picker = weakPicker;
        if (self && picker) [self waitForPickerDismissal:picker completion:completion attempts:attempts + 1];
    });
}
- (void)dismissImportPicker:(UIViewController *)picker completion:(dispatch_block_t)completion {
    __weak typeof(self) weakSelf = self; __weak UIViewController *weakPicker = picker;
    if (picker.isBeingDismissed) {
        id<UIViewControllerTransitionCoordinator> coordinator = picker.transitionCoordinator;
        if (coordinator && [coordinator animateAlongsideTransition:nil completion:^(__unused id<UIViewControllerTransitionCoordinatorContext> context) { completion(); }]) return;
        // A dismissal without a coordinator may take another run-loop turn.
        dispatch_async(dispatch_get_main_queue(), ^{ UIViewController *picker = weakPicker; typeof(self) self = weakSelf; if (picker && self) [self waitForPickerDismissal:picker completion:completion attempts:0]; });
    } else if (picker.presentingViewController) {
        [picker dismissViewControllerAnimated:YES completion:completion];
    } else {
        completion();
    }
}
- (BOOL)prepareImport {
    if (self.importing || self.presentedViewController) return NO;
    if (![PGTGIFStore isSettingsHost] || [[PGTPreferences value:@"GIFItems"] count] >= 50) {
        PGTError(self,[NSError errorWithDomain:PGTDomain code:5 userInfo:@{NSLocalizedDescriptionKey:PGTText(@"请在系统设置中导入；素材库最多50项。",@"Import inside Settings; library limit is 50 items.")}]); return NO;
    }
    [self discardPendingImportResult];
    self.importGeneration++;
    [self setImportBusy:YES];
    return YES;
}
- (void)beginImportFromPhotos {
    if (![self prepareImport]) return;
    NSUInteger generation = self.importGeneration;
    // Let UIKit finish dismissing the native button menu before presenting a controller.
    dispatch_async(dispatch_get_main_queue(), ^{ if (generation == self.importGeneration) [self presentPhotoPickerForGeneration:generation]; });
}
- (void)beginImportFromFiles {
    if (![self prepareImport]) return;
    NSUInteger generation = self.importGeneration;
    dispatch_async(dispatch_get_main_queue(), ^{ if (generation == self.importGeneration) [self presentDocumentPickerForGeneration:generation]; });
}
- (void)presentPhotoPickerForGeneration:(NSUInteger)generation {
    if (generation != self.importGeneration || !self.viewIfLoaded.window) { if (generation == self.importGeneration) [self invalidateImport]; return; }
    PHPickerConfiguration *config = [[PHPickerConfiguration alloc] init]; config.filter = PHPickerFilter.imagesFilter; config.selectionLimit = 1; config.preferredAssetRepresentationMode = PHPickerConfigurationAssetRepresentationModeCurrent;
    PHPickerViewController *picker = [[PHPickerViewController alloc] initWithConfiguration:config]; picker.delegate = self; self.importPicker = picker;
    [self presentViewController:picker animated:YES completion:nil];
}
- (void)presentDocumentPickerForGeneration:(NSUInteger)generation {
    if (generation != self.importGeneration || !self.viewIfLoaded.window) { if (generation == self.importGeneration) [self invalidateImport]; return; }
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeImage] asCopy:YES]; picker.delegate = self; picker.allowsMultipleSelection = NO; self.importPicker = picker;
    [self presentViewController:picker animated:YES completion:nil];
}
- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller {
    if (controller != self.importPicker) return;
    [self invalidateImport];
}
- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    if (controller != self.importPicker || !self.importing) return;
    if (!urls.count) { [self documentPickerWasCancelled:controller]; return; }
    NSUInteger generation = self.importGeneration; NSURL *url = urls.firstObject; __weak typeof(self) weak = self;
    // Start the security scope at the delegate boundary, then retain it through
    // background coordination/read. importURL may start a nested scope itself.
    BOOL scoped = [url startAccessingSecurityScopedResource];
    [self dismissImportPicker:controller completion:^{
        typeof(self) self = weak; if (self) [self completeImportPickerDismissal:generation];
    }];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0), ^{
        @autoreleasepool {
            NSError *error; NSDictionary *item = [PGTGIFStore importURL:url error:&error];
            if (scoped) [url stopAccessingSecurityScopedResource];
            dispatch_async(dispatch_get_main_queue(), ^{
                typeof(self) self = weak; if (self) [self recordImportResult:item error:error generation:generation];
                else if (item) [PGTGIFStore deleteID:item[@"id"] error:NULL];
            });
        }
    });
}
- (void)picker:(PHPickerViewController *)picker didFinishPicking:(NSArray<PHPickerResult *> *)results {
    if (picker != self.importPicker || !self.importing) return;
    NSUInteger generation = self.importGeneration; __weak typeof(self) weak = self;
    if (!results.count) {
        [self dismissImportPicker:picker completion:^{ typeof(self) self = weak; if (self && generation == self.importGeneration) [self invalidateImport]; }];
        return;
    }
    NSItemProvider *provider = results.firstObject.itemProvider;
    NSString *type = [provider hasItemConformingToTypeIdentifier:UTTypeGIF.identifier] ? UTTypeGIF.identifier : nil;
    if (!type) for (NSString *candidate in provider.registeredTypeIdentifiers) {
        UTType *uti = [UTType typeWithIdentifier:candidate];
        if (uti && [uti conformsToType:UTTypeImage]) { type = candidate; break; }
    }
    if (!type) {
        [self recordImportResult:nil error:[NSError errorWithDomain:PGTDomain code:15 userInfo:@{NSLocalizedDescriptionKey:PGTText(@"照片未提供可读取的原图。",@"The photo provider did not offer an image file.")}] generation:generation];
        [self dismissImportPicker:picker completion:^{ typeof(self) self = weak; if (self) [self completeImportPickerDismissal:generation]; }];
        return;
    }
    [provider loadFileRepresentationForTypeIdentifier:type completionHandler:^(NSURL *url, NSError *providerError) {
        @autoreleasepool {
            // Provider URLs are temporary: finish the complete import synchronously
            // inside this callback, and publish only after picker dismissal completes.
            NSError *error = providerError;
            if (!url && !error) error = [NSError errorWithDomain:PGTDomain code:16 userInfo:@{NSLocalizedDescriptionKey:PGTText(@"照片提供器未返回图像文件。",@"The Photos provider returned no image file.")}];
            NSDictionary *item = url ? [PGTGIFStore importURL:url error:&error] : nil;
            dispatch_async(dispatch_get_main_queue(), ^{
                typeof(self) self = weak; if (self) [self recordImportResult:item error:error generation:generation];
                else if (item) [PGTGIFStore deleteID:item[@"id"] error:NULL];
            });
        }
    }];
    [self dismissImportPicker:picker completion:^{ typeof(self) self = weak; if (self) [self completeImportPickerDismissal:generation]; }];
}
- (void)chooseTrailColor {
    if (self.presentedViewController) return;
    UIColorPickerViewController *picker = UIColorPickerViewController.new;
    picker.delegate = self; picker.supportsAlpha = NO;
    picker.selectedColor = PGTTrailColor([PGTPreferences value:@"TrailColor"]);
    picker.title = PGTText(@"轨迹颜色 · 不透明度由原滑杆控制",@"Trail color · opacity uses the existing slider");
    [self presentViewController:picker animated:YES completion:nil];
}
- (void)colorPickerViewControllerDidFinish:(UIColorPickerViewController *)viewController {
    CGFloat r=0,g=0,b=0,a=1;
    if (![viewController.selectedColor getRed:&r green:&g blue:&b alpha:&a] || !isfinite(r) || !isfinite(g) || !isfinite(b)) return;
    NSString *hex = [NSString stringWithFormat:@"#%02X%02X%02X",(unsigned)lround(MAX(0,MIN(1,r))*255),(unsigned)lround(MAX(0,MIN(1,g))*255),(unsigned)lround(MAX(0,MIN(1,b))*255)];
    [self save:@{@"TrailColor":hex}];
}
- (void)recoverGIFs {
    if (self.importing) return;
    self.importing = YES; self.addGIFButton.enabled = NO;
    __weak typeof(self) weak = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0), ^{
        NSError *scanError; NSArray<NSDictionary *> *candidates = [PGTGIFStore recoverableItems:&scanError];
        dispatch_async(dispatch_get_main_queue(), ^{
            typeof(self) self = weak; if (!self) return;
            self.importing = NO; self.addGIFButton.enabled = YES;
            if (!candidates) { PGTError(self,scanError); return; }
            NSMutableArray *items = [[PGTPreferences value:@"GIFItems"] mutableCopy];
            NSMutableSet *known = NSMutableSet.new;
            for (NSDictionary *item in items) [known addObject:[item[@"id"] lowercaseString]];
            NSUInteger added = 0;
            for (NSDictionary *item in candidates) {
                NSString *key = [item[@"id"] lowercaseString];
                if (![known containsObject:key] && items.count < 50) { [items addObject:item]; [known addObject:key]; added++; }
            }
            NSError *saveError;
            if (added && ![PGTPreferences patch:@{@"GIFItems":items} error:&saveError]) {
                [self refresh];
                PGTError(self,[NSError errorWithDomain:PGTDomain code:14 userInfo:@{NSLocalizedDescriptionKey:PGTText(@"恢复索引尚未保存；所有素材字节保持不变，可稍后再次恢复。",@"Recovered index could not be saved. All media bytes remain unchanged; retry recovery later."),NSUnderlyingErrorKey:saveError}]); return;
            }
            [self refresh];
            NSString *message = [NSString stringWithFormat:PGTText(@"已恢复 %lu 张。可在列表选中后使用或确认删除。未知、不安全或无效文件不会自动删除。",@"Recovered %lu items. Select to use or confirm deletion. Unknown, unsafe or invalid files are never automatically removed."),(unsigned long)added];
            UIAlertController *alert = [UIAlertController alertControllerWithTitle:PGTText(@"素材恢复",@"Media recovery") message:message preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:PGTText(@"好",@"OK") style:UIAlertActionStyleDefault handler:nil]];
            [self presentViewController:alert animated:YES completion:nil];
        });
    });
}
- (void)clearSelectedGIF {
    if (self.importing) return;
    NSMutableDictionary *values = [@{@"GIFSelected":@""} mutableCopy];
    // Clearing the active custom media returns to the built-in focus theme;
    // when a built-in theme is already active, preserve that theme and only
    // remove the dormant media selection.
    if ([[PGTPreferences value:@"Style"] isEqualToString:@"gif"]) values[@"Style"] = @"focus";
    if ([self save:values]) UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,PGTText(@"已清除本页素材选择，素材文件未删除",@"Page media selection cleared; media files were not deleted"));
}
- (void)confirmDeleteGIF:(NSString *)identifier {
    if (self.importing || self.presentedViewController || !self.viewIfLoaded.window) return;
    NSUInteger generation = self.importGeneration;
    NSError *lookupError; NSDictionary *chosen = [self liveGIFItemForID:identifier error:&lookupError];
    if (!chosen) { PGTError(self,lookupError); return; }
    NSString *stableID = chosen[@"id"];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:PGTText(@"删除素材？",@"Delete media?") message:chosen[@"name"] preferredStyle:UIAlertControllerStyleAlert]; __weak typeof(self) weak = self;
    [alert addAction:[UIAlertAction actionWithTitle:PGTText(@"删除",@"Delete") style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *action) {
        typeof(self) self = weak; if (!self || self.importing || generation != self.importGeneration || !self.viewIfLoaded.window) return;
        NSError *error; NSDictionary *current = [self liveGIFItemForID:stableID error:&error];
        if (!current) { PGTError(self,error); return; }
        NSString *identifier = current[@"id"];
        NSArray *currentItems = [PGTPreferences value:@"GIFItems"];
        NSMutableArray *items = [currentItems mutableCopy]; NSUInteger targetIndex = NSNotFound;
        for (NSUInteger i=0;i<items.count;i++) if ([items[i][@"id"] caseInsensitiveCompare:identifier] == NSOrderedSame) { if (targetIndex != NSNotFound) { targetIndex = NSNotFound; break; } targetIndex = i; }
        if (targetIndex == NSNotFound) { PGTError(self,[NSError errorWithDomain:PGTDomain code:18 userInfo:@{NSLocalizedDescriptionKey:PGTText(@"素材列表已变更，未执行删除。",@"The media list changed; deletion was not performed.")}]); return; }
        NSDictionary *before = @{@"GIFItems":currentItems,@"GIFSelected":[PGTPreferences value:@"GIFSelected"],@"Style":[PGTPreferences value:@"Style"]};
        [items removeObjectAtIndex:targetIndex];
        NSMutableDictionary *patch = [@{@"GIFItems":items} mutableCopy];
        NSString *selected = before[@"GIFSelected"];
        BOOL deletingSelected = [selected isKindOfClass:NSString.class] && [[selected stringByDeletingPathExtension] caseInsensitiveCompare:identifier] == NSOrderedSame;
        if (deletingSelected) {
            // Do not probe every remaining file synchronously; leave selection empty until the user chooses a row.
            patch[@"GIFSelected"] = @"";
            if ([before[@"Style"] isEqualToString:@"gif"]) patch[@"Style"] = @"focus";
        }
        // Persist the exact row removal before unlink; rollback the index on failure.
        if (patch[@"GIFSelected"]) self.selectionGeneration++;
        if (![PGTPreferences patch:patch error:&error]) { [self refresh]; PGTError(self,error); return; }
        if (![PGTGIFStore deleteID:identifier error:&error]) {
            NSError *restoreError; BOOL restored = [PGTPreferences patch:before error:&restoreError];
            NSString *message = restored ? PGTText(@"文件删除失败，素材原字节和库索引均已保留。可稍后重试。",@"File deletion failed. Original media and library index were preserved; retry later.") : PGTText(@"文件删除失败，素材字节已保留，但索引恢复未能确认。请勿重复导入；稍后重试或联系支持。",@"File deletion failed and media bytes were preserved, but index rollback could not be confirmed. Do not re-import; retry later or contact support.");
            NSMutableDictionary *info = [@{NSLocalizedDescriptionKey:message} mutableCopy];
            if (error) info[NSUnderlyingErrorKey] = error;
            if (restoreError) info[@"PGTIndexRestoreError"] = restoreError;
            [self refresh]; PGTError(self,[NSError errorWithDomain:PGTDomain code:13 userInfo:info]); return;
        }
        [self refresh];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:PGTText(@"取消",@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)applyPreset:(NSUInteger)index {
    // Presets are parameter-only patches. Neither an active GIF/PNG nor an
    // explicitly selected built-in theme is replaced, including while a media
    // selection is still being validated on the serial worker.
    NSArray *presets = @[
        @{ @"GestureCaptions":@YES, @"Multicolor":@NO, @"TrailColor":@"theme", @"TrailDuration":@.65, @"LineWidth":@3.5, @"Opacity":@.7, @"MaterialOpacity":@.7, @"Position":@"center" },
        @{ @"GestureCaptions":@NO, @"Multicolor":@YES, @"TrailColor":@"teal", @"TrailDuration":@.22, @"LineWidth":@2.5, @"Opacity":@.55, @"MaterialOpacity":@.55, @"Position":@"above" },
        @{ @"GestureCaptions":@NO, @"Multicolor":@NO, @"TrailColor":@"theme", @"TrailDuration":@.18, @"LineWidth":@1.5, @"Opacity":@.35, @"MaterialOpacity":@.35, @"Position":@"center" }
    ];
    if (index < presets.count) [self save:presets[index]];
}
- (void)storeCurrentStyleInSlot:(NSString *)slot {
    if (self.importing || self.gifSelectionValidationActive || self.pendingGIFSelectionID.length || (self.pendingStyleSlotGeneration && self.pendingStyleSlotGeneration == self.selectionGeneration)) {
        PGTError(self,[NSError errorWithDomain:PGTDomain code:19 userInfo:@{NSLocalizedDescriptionKey:PGTText(@"素材正在载入，请完成后再保存样式。",@"Media selection is still loading. Save the style after it completes.")}]); return;
    }
    [PGTPreferences reload];
    NSDictionary *snapshot = [PGTPreferences styleSnapshot];
    NSMutableDictionary *slots = [[PGTPreferences value:@"SavedSlots"] mutableCopy]; slots[slot] = snapshot;
    if ([self save:@{@"SavedSlots":slots}]) UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,PGTText(@"样式已保存",@"Style saved"));
}
- (void)afterSlotAlert:(UIAlertController *)alert completion:(dispatch_block_t)completion attempts:(NSUInteger)attempts {
    if (!self.viewIfLoaded.window || self.isMovingFromParentViewController || self.isBeingDismissed) return;
    if (!alert.presentingViewController && !alert.isBeingDismissed && !self.presentedViewController) { completion(); return; }
    if (attempts >= 40) { // Bounded two-second wait; no action on timeout.
        self.status.text = PGTText(@"界面关闭等待超时，样式操作未执行，请重试。",@"The dialog did not finish closing. No style action was applied; please retry.");
        UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,self.status.text);
        return;
    }
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(50 * NSEC_PER_MSEC)), dispatch_get_main_queue(), ^{
        [weakSelf afterSlotAlert:alert completion:completion attempts:attempts+1];
    });
}
- (void)clearPendingStyleSlot:(NSUInteger)generation {
    if (self.pendingStyleSlotGeneration == generation) {
        self.pendingStyleSlotGeneration = 0;
        self.pendingStyleSlotOverrides = nil;
    }
}
- (void)applySavedStyle:(NSDictionary *)saved {
    NSMutableDictionary *resolved = saved.mutableCopy;
    // Preserve the active style and exact media filename, never resurrect a
    // dormant GIFSelected value belonging to an explicitly saved built-in style.
    if (![saved[@"Style"] isEqualToString:@"gif"]) [resolved removeObjectForKey:@"GIFSelected"];
    if (!resolved[@"MaterialOpacity"]) resolved[@"MaterialOpacity"] = saved[@"Opacity"];
    if (!resolved[@"HideTouchCircle"]) resolved[@"HideTouchCircle"] = @NO;
    if (self.pendingStyleSlotGeneration && self.pendingStyleSlotGeneration == self.selectionGeneration) {
        [resolved addEntriesFromDictionary:self.pendingStyleSlotOverrides ?: @{}];
    }
    [self save:resolved];
}
- (void)loadStyleSlot:(NSString *)slot {
    NSDictionary *saved = [PGTPreferences value:@"SavedSlots"][slot]; if (!saved || self.importing) return;
    NSUInteger generation = ++self.selectionGeneration;
    NSUInteger lifetime = self.importGeneration;
    self.pendingGIFSelectionID = nil;
    if (![saved[@"Style"] isEqualToString:@"gif"]) { [self applySavedStyle:saved]; return; }
    NSString *filename = saved[@"GIFSelected"], *identifier = [filename stringByDeletingPathExtension];
    self.pendingStyleSlotGeneration = generation;
    self.pendingStyleSlotOverrides = NSMutableDictionary.new;
    __weak typeof(self) weakSelf = self;
    dispatch_async(PGTMediaWorkQueue(), ^{
        @autoreleasepool {
            typeof(self) workerSelf = weakSelf;
            NSString *validated = (workerSelf && generation == workerSelf.selectionGeneration) ? [PGTGIFStore filenameForID:identifier] : nil;
            dispatch_async(dispatch_get_main_queue(), ^{
                typeof(self) self = weakSelf;
                if (!self) return;
                if (generation != self.selectionGeneration || lifetime != self.importGeneration || self.importing || !self.viewIfLoaded.window) { [self clearPendingStyleSlot:generation]; return; }
                if (![[PGTPreferences value:@"SavedSlots"][slot] isEqual:saved]) { [self clearPendingStyleSlot:generation]; return; }
                if (!filename.length || ![validated isEqualToString:filename]) {
                    [self clearPendingStyleSlot:generation];
                    PGTError(self,[NSError errorWithDomain:PGTDomain code:8 userInfo:@{NSLocalizedDescriptionKey:PGTText(@"该样式保存的 GIF / 图片素材缺失或已变更，当前选择未改动。",@"The saved GIF / image is missing or changed. Your current selection was not changed.")}]); return;
                }
                [self applySavedStyle:saved];
            });
        }
    });
}
- (void)slotsSaving:(BOOL)saving {
    NSDictionary *slots = [PGTPreferences value:@"SavedSlots"];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:saving ? PGTText(@"保存到样式槽",@"Save style to slot") : PGTText(@"读取样式槽",@"Load a style slot") message:PGTText(@"仅保存外观参数，不修改总开关、语言和黑名单。",@"Only appearance is saved; enable, language and blacklist are not changed.") preferredStyle:UIAlertControllerStyleAlert]; __weak typeof(self) weak = self;
    NSUInteger lifetime = self.importGeneration;
    __weak UIAlertController *weakAlert = alert;
    for (NSString *slot in @[@"1",@"2",@"3"]) {
        BOOL occupied = slots[slot] != nil;
        NSString *title = [NSString stringWithFormat:PGTText(@"样式 %@ · %@",@"Slot %@ · %@"),slot,occupied ? PGTText(@"已保存",@"Saved") : PGTText(@"空",@"Empty")];
        UIAlertAction *action = [UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *selected) {
            typeof(self) self = weak; UIAlertController *menu = weakAlert; if (!self || !menu) return;
            [self afterSlotAlert:menu completion:^{
                typeof(self) self = weak; if (!self || lifetime != self.importGeneration) return;
                if (!saving) { [self loadStyleSlot:slot]; return; }
                if (![PGTPreferences value:@"SavedSlots"][slot]) { [self storeCurrentStyleInSlot:slot]; return; }
                UIAlertController *confirm = [UIAlertController alertControllerWithTitle:PGTText(@"覆盖此样式槽？",@"Overwrite this slot?") message:title preferredStyle:UIAlertControllerStyleAlert];
                __weak UIAlertController *weakConfirm = confirm;
                [confirm addAction:[UIAlertAction actionWithTitle:PGTText(@"覆盖",@"Overwrite") style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *overwrite) {
                    UIAlertController *dialog = weakConfirm; if (!dialog) return;
                    [weak afterSlotAlert:dialog completion:^{
                        typeof(self) self = weak;
                        if (self && lifetime == self.importGeneration) [self storeCurrentStyleInSlot:slot];
                    } attempts:0];
                }]];
                [confirm addAction:[UIAlertAction actionWithTitle:PGTText(@"取消",@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
                [self presentViewController:confirm animated:YES completion:nil];
            } attempts:0];
        }];
        action.enabled = saving || occupied; [alert addAction:action];
    }
    [alert addAction:[UIAlertAction actionWithTitle:PGTText(@"取消",@"Cancel") style:UIAlertActionStyleCancel handler:nil]]; [self presentViewController:alert animated:YES completion:nil];
}
@end
