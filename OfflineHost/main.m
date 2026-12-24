#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>
#import <AVFAudio/AVFAudio.h>
#import <TargetConditionals.h>

@interface OfflineController : UIViewController <WKScriptMessageHandler, WKNavigationDelegate, AVSpeechSynthesizerDelegate>
@property (nonatomic,strong) WKWebView *browser;
@property (nonatomic,strong) AVSpeechSynthesizer *reader;
@property (nonatomic,assign) NSUInteger failures;
@end

@implementation OfflineController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor colorWithRed:0.082 green:0.114 blue:0.125 alpha:1];
    WKWebViewConfiguration *configuration = [WKWebViewConfiguration new];
    WKUserContentController *content = configuration.userContentController;
    [content addScriptMessageHandler:self name:@"trainer"];
    NSString *saved = [NSUserDefaults.standardUserDefaults stringForKey:@"trainer.v1"];
    if (saved.length) {
        NSData *data = [NSJSONSerialization dataWithJSONObject:@[saved] options:0 error:nil];
        NSString *json = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
        if (json) {
            NSString *source = [NSString stringWithFormat:@"window.savedTraining=(%@)[0];",json];
            WKUserScript *initial = [[WKUserScript alloc] initWithSource:source injectionTime:WKUserScriptInjectionTimeAtDocumentStart forMainFrameOnly:YES];
            [content addUserScript:initial];
        }
    }
    WKWebView *web = [[WKWebView alloc] initWithFrame:CGRectZero configuration:configuration];
    web.navigationDelegate = self;
    web.opaque = NO;
    web.backgroundColor = self.view.backgroundColor;
    web.scrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    web.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:web];
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [web.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [web.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [web.topAnchor constraintEqualToAnchor:safe.topAnchor],
        [web.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor]
    ]];
    self.browser = web;
    [self openContent];
}

- (void)openContent {
    NSURL *file = [NSBundle.mainBundle URLForResource:@"index" withExtension:@"html" subdirectory:@"Lessons"];
    if (file.isFileURL) {
        [self.browser loadFileURL:file allowingReadAccessToURL:file.URLByDeletingLastPathComponent];
    } else {
        [self showError];
    }
}

- (void)showError {
    self.browser.hidden = YES;
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setTitle:@"Unable to load lessons. Tap to retry." forState:UIControlStateNormal];
    button.frame = self.view.bounds;
    button.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [button addTarget:self action:@selector(retry:) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:button];
}
- (void)retry:(UIButton *)button {
    [button removeFromSuperview];
    self.browser.hidden = NO;
    self.failures = 0;
    [self openContent];
}
- (void)webViewWebContentProcessDidTerminate:(WKWebView *)web {
    if (++self.failures < 3) [self openContent]; else [self showError];
}
- (void)webView:(WKWebView *)web didFailProvisionalNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    if (error.code != NSURLErrorCancelled) [self showError];
}
- (void)webView:(WKWebView *)web decidePolicyForNavigationAction:(WKNavigationAction *)action decisionHandler:(void (^)(WKNavigationActionPolicy))handler {
    handler(action.request.URL.isFileURL ? WKNavigationActionPolicyAllow : WKNavigationActionPolicyCancel);
}
- (void)userContentController:(WKUserContentController *)controller didReceiveScriptMessage:(WKScriptMessage *)message {
    if (!message.frameInfo.isMainFrame || message.webView != self.browser ||
        ![message.body isKindOfClass:NSDictionary.class]) return;
    NSDictionary *body = message.body;
    NSString *action = body[@"action"];
    if (![action isKindOfClass:NSString.class]) return;
    if ([action isEqualToString:@"save"]) {
        NSString *state = body[@"state"];
        if ([state isKindOfClass:NSString.class] && state.length < 500000)
            [NSUserDefaults.standardUserDefaults setObject:state forKey:@"trainer.v1"];
    } else if ([action isEqualToString:@"stop"]) {
        [self.reader stopSpeakingAtBoundary:AVSpeechBoundaryImmediate];
    } else if ([action isEqualToString:@"speak"]) {
        NSString *text = body[@"text"];
        if (![text isKindOfClass:NSString.class] || text.length == 0 || text.length > 3000) return;
        if (!self.reader) {
            self.reader = [AVSpeechSynthesizer new];
            self.reader.delegate = self;
        }
        AVSpeechUtterance *speech = [AVSpeechUtterance speechUtteranceWithString:text];
        AVSpeechSynthesisVoice *best = [AVSpeechSynthesisVoice voiceWithLanguage:@"en-US"];
        for (AVSpeechSynthesisVoice *v in AVSpeechSynthesisVoice.speechVoices)
            if ([v.language hasPrefix:@"en-"] && v.quality > best.quality) best = v;
        speech.voice = best;
        float speed = [body[@"rate"] isKindOfClass:NSNumber.class] ? [body[@"rate"] floatValue] : 1;
        speech.rate = AVSpeechUtteranceDefaultSpeechRate + (fminf(2,fmaxf(speed,0.65f))-1)*0.26f;
        [self.reader speakUtterance:speech];
    }
#if TARGET_OS_SIMULATOR
    else if ([action isEqualToString:@"smoke"] && [body[@"value"] isEqual:@"ready"]) {
        NSURL *dir = [NSFileManager.defaultManager URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].firstObject;
        [@"ready" writeToURL:[dir URLByAppendingPathComponent:@"ready"] atomically:YES encoding:NSUTF8StringEncoding error:nil];
    }
#endif
}
- (void)speechSynthesizer:(AVSpeechSynthesizer *)synth didFinishSpeechUtterance:(AVSpeechUtterance *)utterance {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.browser evaluateJavaScript:@"window.voiceFinished && window.voiceFinished()" completionHandler:nil];
    });
}
@end

@interface HostScene : UIResponder <UIWindowSceneDelegate>
@property (nonatomic,strong) UIWindow *window;
@end
@implementation HostScene
- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session options:(UISceneConnectionOptions *)options {
    if (![scene isKindOfClass:UIWindowScene.class]) return;
    self.window = [[UIWindow alloc] initWithWindowScene:(UIWindowScene *)scene];
    self.window.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    self.window.rootViewController = [OfflineController new];
    [self.window makeKeyAndVisible];
}
- (void)sceneDidEnterBackground:(UIScene *)scene {
    OfflineController *root = (OfflineController *)self.window.rootViewController;
    [root.reader stopSpeakingAtBoundary:AVSpeechBoundaryImmediate];
    [root.browser evaluateJavaScript:@"window.clearVoice && window.clearVoice()" completionHandler:nil];
}
@end
@interface HostDelegate : UIResponder <UIApplicationDelegate>
@end
@implementation HostDelegate
- (UISceneConfiguration *)application:(UIApplication *)application configurationForConnectingSceneSession:(UISceneSession *)session options:(UISceneConnectionOptions *)options {
    UISceneConfiguration *configuration = [[UISceneConfiguration alloc] initWithName:@"Main" sessionRole:session.role];
    configuration.delegateClass = HostScene.class;
    return configuration;
}
@end
int main(int argc, char **argv) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass(HostDelegate.class));
    }
}
