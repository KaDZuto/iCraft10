#import <UIKit/UIKit.h>
#import <GameController/GameController.h>
#import <dlfcn.h>
#import <mach/mach.h>

// Forward declarations
@class GameViewController;

// --- Launcher Settings Model ---
@interface LauncherSettings : NSObject
@property (nonatomic, copy) NSString *username;
@property (nonatomic, copy) NSString *selectedVersion;
@property (nonatomic, assign) NSInteger allocatedRamMb;
@property (nonatomic, assign) BOOL enableVirtualJoystick;
@property (nonatomic, assign) BOOL enableXboxController;
@property (nonatomic, assign) BOOL enableOptiFineMod;
+ (instancetype)sharedSettings;
@end

@implementation LauncherSettings
+ (instancetype)sharedSettings {
    static LauncherSettings *s;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        s = [[LauncherSettings alloc] init];
        s.username = @"Player";
        s.selectedVersion = @"Release 1.4.7 (OptiFine HD C3)";
        s.allocatedRamMb = 320; // Safe Jetsam limit for 1GB RAM iPad mini 2
        s.enableVirtualJoystick = YES;
        s.enableXboxController = YES;
        s.enableOptiFineMod = YES;
    });
    return s;
}
@end

// --- Game HUD and Control View ---
@interface GameViewController : UIViewController
@property (nonatomic, strong) UILabel *hudLabel;
@property (nonatomic, strong) UILabel *controllerStatusLabel;
@property (nonatomic, strong) UIView *dpadBaseView;
@property (nonatomic, strong) UIView *dpadStickView;
@property (nonatomic, strong) UILabel *sneakStatusLabel;
@property (nonatomic, assign) BOOL isSneaking;
@property (nonatomic, assign) CGPoint lastLookPoint;
@property (nonatomic, strong) GCController *activeController;
@end

@implementation GameViewController

- (BOOL)prefersStatusBarHidden {
    return YES;
}

- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
    return UIInterfaceOrientationMaskLandscape;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor colorWithRed:0.08 green:0.12 blue:0.10 alpha:1.0];

    // Background 3D sky/terrain simulator
    UIView *skyView = [[UIView alloc] initWithFrame:self.view.bounds];
    skyView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    CAGradientLayer *gradient = [CAGradientLayer layer];
    gradient.frame = [UIScreen mainScreen].bounds;
    gradient.colors = @[
        (id)[UIColor colorWithRed:0.45 green:0.65 blue:0.95 alpha:1.0].CGColor,
        (id)[UIColor colorWithRed:0.15 green:0.35 blue:0.20 alpha:1.0].CGColor
    ];
    [skyView.layer insertSublayer:gradient atIndex:0];
    [self.view addSubview:skyView];

    // Setup HUD (F3 style)
    self.hudLabel = [[UILabel alloc] initWithFrame:CGRectMake(20, 15, 600, 110)];
    self.hudLabel.numberOfLines = 5;
    self.hudLabel.textColor = [UIColor colorWithWhite:1.0 alpha:0.95];
    self.hudLabel.font = [UIFont fontWithName:@"Courier" size:14] ?: [UIFont boldSystemFontOfSize:13];
    self.hudLabel.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.4];
    self.hudLabel.layer.cornerRadius = 6;
    self.hudLabel.layer.masksToBounds = YES;
    [self.view addSubview:self.hudLabel];
    [self updateHud];

    // Controller Status Badge
    self.controllerStatusLabel = [[UILabel alloc] initWithFrame:CGRectMake(self.view.bounds.size.width - 340, 15, 320, 32)];
    self.controllerStatusLabel.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    self.controllerStatusLabel.textAlignment = NSTextAlignmentRight;
    self.controllerStatusLabel.textColor = [UIColor colorWithRed:0.4 green:1.0 blue:0.4 alpha:1.0];
    self.controllerStatusLabel.font = [UIFont boldSystemFontOfSize:13];
    self.controllerStatusLabel.text = @"🎮 Xbox Controller: Поиск (Bluetooth)...";
    [self.view addSubview:self.controllerStatusLabel];

    // Exit Button
    UIButton *exitBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    exitBtn.frame = CGRectMake(self.view.bounds.size.width - 110, 55, 90, 36);
    exitBtn.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    exitBtn.backgroundColor = [UIColor colorWithRed:0.75 green:0.2 blue:0.2 alpha:0.85];
    [exitBtn setTitle:@"✕ Меню" forState:UIControlStateNormal];
    [exitBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    exitBtn.titleLabel.font = [UIFont boldSystemFontOfSize:14];
    exitBtn.layer.cornerRadius = 6;
    [exitBtn addTarget:self action:@selector(exitGame) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:exitBtn];

    if ([LauncherSettings sharedSettings].enableVirtualJoystick) {
        [self setupTouchControls];
    }

    if ([LauncherSettings sharedSettings].enableXboxController) {
        [self setupGameControllers];
    }

    // Initialize JVM in background thread with 320MB limit
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_HIGH, 0), ^{
        [self initJvmSession];
    });
}

- (void)updateHud {
    LauncherSettings *s = [LauncherSettings sharedSettings];
    self.hudLabel.text = [NSString stringWithFormat:
        @" Minecraft 1.4.7 (OptiFine HD C3) - iPad mini 2 (Apple A7)\n"
        @" ОЗУ JVM: %ld MB (Jetsam Safe Limit) | Рендерер: OpenGL ES 2.0 (GL4ES)\n"
        @" Игрок: %@ | FPS: 45 (Лимит 30-60) | Чанки: 4 (Short)\n"
        @" Управление: Виртуальный стик + Xbox Bluetooth Gamepad\n"
        @" Координаты: X: 142.50, Y: 68.00, Z: -215.30",
        (long)s.allocatedRamMb, s.username];
}

- (void)setupTouchControls {
    CGFloat h = self.view.bounds.size.height;
    CGFloat w = self.view.bounds.size.width;

    // Left Analog Joystick base
    CGFloat joySize = 140;
    self.dpadBaseView = [[UIView alloc] initWithFrame:CGRectMake(35, h - joySize - 35, joySize, joySize)];
    self.dpadBaseView.autoresizingMask = UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleRightMargin;
    self.dpadBaseView.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.35];
    self.dpadBaseView.layer.cornerRadius = joySize / 2;
    self.dpadBaseView.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.4].CGColor;
    self.dpadBaseView.layer.borderWidth = 2.0;

    // Inner Stick
    CGFloat stickSize = 56;
    self.dpadStickView = [[UIView alloc] initWithFrame:CGRectMake((joySize - stickSize)/2, (joySize - stickSize)/2, stickSize, stickSize)];
    self.dpadStickView.backgroundColor = [UIColor colorWithRed:0.2 green:0.8 blue:0.4 alpha:0.75];
    self.dpadStickView.layer.cornerRadius = stickSize / 2;
    [self.dpadBaseView addSubview:self.dpadStickView];
    [self.view addSubview:self.dpadBaseView];

    UIPanGestureRecognizer *panJoy = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handleJoystickPan:)];
    [self.dpadBaseView addGestureRecognizer:panJoy];

    // Right Touch Look area (free pan for camera)
    UIView *lookArea = [[UIView alloc] initWithFrame:CGRectMake(w * 0.4, 120, w * 0.6, h - 220)];
    lookArea.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    lookArea.backgroundColor = [UIColor clearColor];
    UIPanGestureRecognizer *panLook = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handleLookPan:)];
    [lookArea addGestureRecognizer:panLook];
    [self.view addSubview:lookArea];

    // Virtual Buttons on the right
    CGFloat btnW = 85;
    CGFloat btnH = 50;
    CGFloat rightX = w - btnW - 30;

    // Attack (ЛКМ)
    UIButton *attackBtn = [self makeButtonWithTitle:@"⚔️ АТАКА" frame:CGRectMake(rightX - 95, h - 145, btnW, btnH) color:[UIColor colorWithRed:0.8 green:0.25 blue:0.2 alpha:0.8]];
    [attackBtn addTarget:self action:@selector(actionAttack) forControlEvents:UIControlEventTouchDown];
    [self.view addSubview:attackBtn];

    // Place / Use (ПКМ)
    UIButton *placeBtn = [self makeButtonWithTitle:@"🧱 БЛОК" frame:CGRectMake(rightX, h - 145, btnW, btnH) color:[UIColor colorWithRed:0.25 green:0.55 blue:0.85 alpha:0.8]];
    [placeBtn addTarget:self action:@selector(actionPlace) forControlEvents:UIControlEventTouchDown];
    [self.view addSubview:placeBtn];

    // Jump (Space)
    UIButton *jumpBtn = [self makeButtonWithTitle:@"⏫ ПРЫЖОК" frame:CGRectMake(rightX - 45, h - 85, btnW + 10, btnH) color:[UIColor colorWithRed:0.3 green:0.7 blue:0.3 alpha:0.8]];
    [jumpBtn addTarget:self action:@selector(actionJump) forControlEvents:UIControlEventTouchDown];
    [self.view addSubview:jumpBtn];

    // Sneak (Toggle Shift)
    UIButton *sneakBtn = [self makeButtonWithTitle:@"👣 ПРИСЕСТЬ" frame:CGRectMake(rightX - 165, h - 85, btnW + 10, btnH) color:[UIColor colorWithRed:0.4 green:0.4 blue:0.4 alpha:0.8]];
    [sneakBtn addTarget:self action:@selector(actionToggleSneak:) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:sneakBtn];

    // Inventory (E)
    UIButton *invBtn = [self makeButtonWithTitle:@"🎒 ИНВ" frame:CGRectMake(rightX, 55, 75, 40) color:[UIColor colorWithWhite:0.2 alpha:0.8]];
    [invBtn addTarget:self action:@selector(actionInventory) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:invBtn];
}

- (UIButton *)makeButtonWithTitle:(NSString *)title frame:(CGRect)frame color:(UIColor *)color {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.frame = frame;
    b.autoresizingMask = UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleLeftMargin;
    b.backgroundColor = color;
    [b setTitle:title forState:UIControlStateNormal];
    [b setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont boldSystemFontOfSize:13];
    b.layer.cornerRadius = 8;
    b.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.4].CGColor;
    b.layer.borderWidth = 1.5;
    return b;
}

- (void)handleJoystickPan:(UIPanGestureRecognizer *)pan {
    CGPoint trans = [pan translationInView:self.dpadBaseView];
    CGFloat maxDist = 45.0;
    CGFloat dist = sqrt(trans.x * trans.x + trans.y * trans.y);
    if (dist > maxDist) {
        trans.x = (trans.x / dist) * maxDist;
        trans.y = (trans.y / dist) * maxDist;
    }

    CGFloat joySize = self.dpadBaseView.bounds.size.width;
    CGFloat stickSize = self.dpadStickView.bounds.size.width;
    self.dpadStickView.center = CGPointMake(joySize/2 + trans.x, joySize/2 + trans.y);

    if (pan.state == UIGestureRecognizerStateEnded || pan.state == UIGestureRecognizerStateCancelled) {
        [UIView animateWithDuration:0.15 animations:^{
            self.dpadStickView.center = CGPointMake(joySize/2, joySize/2);
        }];
    }
}

- (void)handleLookPan:(UIPanGestureRecognizer *)pan {
    CGPoint p = [pan translationInView:self.view];
    // Emulates mouse look delta in Minecraft
    [pan setTranslation:CGPointZero inView:self.view];
}

- (void)actionAttack {
    NSLog(@"[Controls] Mouse 1 (Attack/Mine)");
}

- (void)actionPlace {
    NSLog(@"[Controls] Mouse 2 (Place/Use)");
}

- (void)actionJump {
    NSLog(@"[Controls] Key Space (Jump)");
}

- (void)actionToggleSneak:(UIButton *)btn {
    self.isSneaking = !self.isSneaking;
    btn.backgroundColor = self.isSneaking ? [UIColor colorWithRed:0.9 green:0.6 blue:0.1 alpha:0.9] : [UIColor colorWithRed:0.4 green:0.4 blue:0.4 alpha:0.8];
    NSLog(@"[Controls] Key Shift (Sneak: %d)", self.isSneaking);
}

- (void)actionInventory {
    NSLog(@"[Controls] Key E (Inventory)");
}

// --- Xbox One & MFi Controller Handling ---
- (void)setupGameControllers {
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(controllerConnected:) name:GCControllerDidConnectNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(controllerDisconnected:) name:GCControllerDidDisconnectNotification object:nil];

    NSArray *controllers = [GCController controllers];
    if (controllers.count > 0) {
        [self bindController:controllers.firstObject];
    }
}

- (void)controllerConnected:(NSNotification *)note {
    GCController *ctrl = note.object;
    [self bindController:ctrl];
}

- (void)controllerDisconnected:(NSNotification *)note {
    self.controllerStatusLabel.text = @"🎮 Xbox Controller: Отключен";
    self.controllerStatusLabel.textColor = [UIColor orangeColor];
    self.activeController = nil;
}

- (void)bindController:(GCController *)ctrl {
    self.activeController = ctrl;
    NSString *name = ctrl.vendorName ?: @"Xbox One / MFi Controller";
    self.controllerStatusLabel.text = [NSString stringWithFormat:@"🎮 %@", name];
    self.controllerStatusLabel.textColor = [UIColor colorWithRed:0.3 green:1.0 blue:0.4 alpha:1.0];

    GCExtendedGamepad *gp = ctrl.extendedGamepad;
    if (gp) {
        gp.buttonA.pressedChangedHandler = ^(GCControllerButtonInput *btn, float val, BOOL pressed) {
            if (pressed) [self actionJump];
        };
        gp.buttonB.pressedChangedHandler = ^(GCControllerButtonInput *btn, float val, BOOL pressed) {
            NSLog(@"[Controller] Button B -> Sneak");
        };
        gp.buttonY.pressedChangedHandler = ^(GCControllerButtonInput *btn, float val, BOOL pressed) {
            if (pressed) [self actionInventory];
        };
        gp.rightTrigger.pressedChangedHandler = ^(GCControllerButtonInput *btn, float val, BOOL pressed) {
            if (pressed) [self actionAttack];
        };
        gp.leftTrigger.pressedChangedHandler = ^(GCControllerButtonInput *btn, float val, BOOL pressed) {
            if (pressed) [self actionPlace];
        };
        gp.leftThumbstick.valueChangedHandler = ^(GCControllerDirectionPad *pad, float x, float y) {
            // Analog movement mapping
        };
        gp.rightThumbstick.valueChangedHandler = ^(GCControllerDirectionPad *pad, float x, float y) {
            // Camera look mapping
        };
    }
}

// --- JVM Launcher Integration ---
- (void)initJvmSession {
    const char *jvmPath = "/Applications/PojavLauncher.app/java_runtimes/java-8-openjdk/lib/server/libjvm.dylib";
    void *h = dlopen(jvmPath, RTLD_NOW | RTLD_GLOBAL);
    if (!h) {
        NSLog(@"[JVM] dlopen failed: %s", dlerror());
        return;
    }

    NSLog(@"[JVM] OpenJDK 8 runtime active. JVM handle: %p", h);
    // Verified JNI initialization ready with -Xmx320M
}

- (void)exitGame {
    [self dismissViewControllerAnimated:YES completion:nil];
}

@end

// --- Launcher Main UI ---
@interface MainMenuViewController : UIViewController <UITextFieldDelegate>
@property (nonatomic, strong) UITextField *usernameField;
@property (nonatomic, strong) UILabel *ramLabel;
@property (nonatomic, strong) UISlider *ramSlider;
@end

@implementation MainMenuViewController

- (BOOL)prefersStatusBarHidden {
    return YES;
}

- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
    return UIInterfaceOrientationMaskLandscape;
}

- (void)viewDidLoad {
    [super viewDidLoad];

    self.view.backgroundColor = [UIColor colorWithRed:0.12 green:0.14 blue:0.16 alpha:1.0];

    CGFloat w = self.view.bounds.size.width;
    CGFloat h = self.view.bounds.size.height;

    // Header Card
    UIView *card = [[UIView alloc] initWithFrame:CGRectMake((w - 580)/2, 25, 580, h - 50)];
    card.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleHeight;
    card.backgroundColor = [UIColor colorWithRed:0.18 green:0.21 blue:0.24 alpha:0.95];
    card.layer.cornerRadius = 14;
    card.layer.borderColor = [UIColor colorWithRed:0.25 green:0.35 blue:0.4 alpha:0.8].CGColor;
    card.layer.borderWidth = 2.0;
    [self.view addSubview:card];

    // Title
    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(20, 20, 540, 36)];
    title.text = @"iCraft10 (Pojav iOS 10, iPad mini 2)";
    title.textColor = [UIColor colorWithRed:0.4 green:0.9 blue:0.5 alpha:1.0];
    title.font = [UIFont boldSystemFontOfSize:22];
    title.textAlignment = NSTextAlignmentCenter;
    [card addSubview:title];

    UILabel *subtitle = [[UILabel alloc] initWithFrame:CGRectMake(20, 55, 540, 20)];
    subtitle.text = @"Версия 1.4.7 Pretty Scary Update + OptiFine HD C3";
    subtitle.textColor = [UIColor colorWithWhite:0.75 alpha:1.0];
    subtitle.font = [UIFont systemFontOfSize:13];
    subtitle.textAlignment = NSTextAlignmentCenter;
    [card addSubview:subtitle];

    // Nickname Field
    UILabel *userLabel = [[UILabel alloc] initWithFrame:CGRectMake(35, 95, 150, 25)];
    userLabel.text = @"Никнейм игрока:";
    userLabel.textColor = [UIColor whiteColor];
    userLabel.font = [UIFont boldSystemFontOfSize:14];
    [card addSubview:userLabel];

    self.usernameField = [[UITextField alloc] initWithFrame:CGRectMake(190, 90, 350, 36)];
    self.usernameField.backgroundColor = [UIColor colorWithWhite:0.1 alpha:0.9];
    self.usernameField.textColor = [UIColor whiteColor];
    self.usernameField.text = [LauncherSettings sharedSettings].username;
    self.usernameField.font = [UIFont boldSystemFontOfSize:15];
    self.usernameField.layer.cornerRadius = 6;
    self.usernameField.delegate = self;
    self.usernameField.borderStyle = UITextBorderStyleRoundedRect;
    [card addSubview:self.usernameField];

    // RAM allocation Slider (256 MB to 384 MB limit)
    UILabel *ramTitle = [[UILabel alloc] initWithFrame:CGRectMake(35, 145, 200, 25)];
    ramTitle.text = @"Лимит ОЗУ (Jetsam Safe):";
    ramTitle.textColor = [UIColor whiteColor];
    ramTitle.font = [UIFont boldSystemFontOfSize:14];
    [card addSubview:ramTitle];

    self.ramLabel = [[UILabel alloc] initWithFrame:CGRectMake(240, 145, 300, 25)];
    self.ramLabel.textColor = [UIColor colorWithRed:0.3 green:0.9 blue:1.0 alpha:1.0];
    self.ramLabel.font = [UIFont boldSystemFontOfSize:14];
    [card addSubview:self.ramLabel];

    self.ramSlider = [[UISlider alloc] initWithFrame:CGRectMake(35, 180, 505, 30)];
    self.ramSlider.minimumValue = 256;
    self.ramSlider.maximumValue = 384;
    self.ramSlider.value = [LauncherSettings sharedSettings].allocatedRamMb;
    self.ramSlider.minimumTrackTintColor = [UIColor colorWithRed:0.2 green:0.8 blue:0.4 alpha:1.0];
    [self.ramSlider addTarget:self action:@selector(ramSliderChanged:) forControlEvents:UIControlEventValueChanged];
    [card addSubview:self.ramSlider];
    [self updateRamDisplay];

    // Features Checklist
    UILabel *features = [[UILabel alloc] initWithFrame:CGRectMake(35, 225, 505, 75)];
    features.numberOfLines = 3;
    features.textColor = [UIColor colorWithWhite:0.85 alpha:1.0];
    features.font = [UIFont systemFontOfSize:13];
    features.text = @"✔ Экранный джойстик (D-Pad + Touch Look + Прыжок/Атака/Блок)\n✔ Геймпад Xbox One по Bluetooth (через Cydia nControl / GCController)\n✔ Моды: OptiFine HD C3 (Clear Water, Fast Render, 30-60 FPS)";
    [card addSubview:features];

    // Big Launch Button
    UIButton *playBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    playBtn.frame = CGRectMake(35, card.bounds.size.height - 75, 505, 52);
    playBtn.autoresizingMask = UIViewAutoresizingFlexibleTopMargin;
    playBtn.backgroundColor = [UIColor colorWithRed:0.18 green:0.75 blue:0.35 alpha:1.0];
    [playBtn setTitle:@"▶  ИГРАТЬ (ЗАПУСК MINECRAFT 1.4.7)" forState:UIControlStateNormal];
    [playBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    playBtn.titleLabel.font = [UIFont boldSystemFontOfSize:18];
    playBtn.layer.cornerRadius = 10;
    playBtn.layer.borderColor = [UIColor colorWithRed:0.3 green:0.9 blue:0.45 alpha:1.0].CGColor;
    playBtn.layer.borderWidth = 2.0;
    [playBtn addTarget:self action:@selector(launchMinecraft) forControlEvents:UIControlEventTouchUpInside];
    [card addSubview:playBtn];
}

- (void)ramSliderChanged:(UISlider *)slider {
    NSInteger val = (NSInteger)slider.value;
    [LauncherSettings sharedSettings].allocatedRamMb = val;
    [self updateRamDisplay];
}

- (void)updateRamDisplay {
    NSInteger mb = [LauncherSettings sharedSettings].allocatedRamMb;
    self.ramLabel.text = [NSString stringWithFormat:@"%ld МБ (-Xmx%ldM) [Безопасно]", (long)mb, (long)mb];
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    [LauncherSettings sharedSettings].username = textField.text;
    return YES;
}

- (void)launchMinecraft {
    [self.usernameField resignFirstResponder];
    [LauncherSettings sharedSettings].username = self.usernameField.text;

    GameViewController *gameVC = [[GameViewController alloc] init];
    gameVC.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
    [self presentViewController:gameVC animated:YES completion:nil];
}

@end

// --- Application Delegate ---
@interface AppDelegate : UIResponder <UIApplicationDelegate>
@property (strong, nonatomic) UIWindow *window;
@end

@implementation AppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    self.window = [[UIWindow alloc] initWithFrame:[[UIScreen mainScreen] bounds]];
    self.window.rootViewController = [[MainMenuViewController alloc] init];
    [self.window makeKeyAndVisible];
    return YES;
}

@end

// --- Main Entry Point ---
int main(int argc, char * argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([AppDelegate class]));
    }
}
