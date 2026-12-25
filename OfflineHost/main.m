#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>
#import <AVFAudio/AVFAudio.h>
#import <TargetConditionals.h>

typedef void (^CloudReply)(id, NSString *);
@interface Portal : NSObject <WKNavigationDelegate, WKScriptMessageHandlerWithReply>
@property (nonatomic,weak) UIViewController *owner;
@property (nonatomic,strong) WKWebView *web;
@property (nonatomic,strong) UINavigationController *sheet;
@property (nonatomic,copy) CloudReply pending;
@property (nonatomic,copy) NSString *origin, *script, *body;
@property (nonatomic) BOOL ready, clearing;
@property (nonatomic) NSUInteger serial;
@end

@implementation Portal
- (instancetype)init {
    if ((self=[super init])) {
        _origin = [NSBundle.mainBundle objectForInfoDictionaryKey:@"SyncOrigin"];
        NSURL *url=[NSBundle.mainBundle URLForResource:@"network" withExtension:@"js" subdirectory:@"Lessons"];
        if (url) _script=[NSString stringWithContentsOfURL:url encoding:NSUTF8StringEncoding error:nil];
    }
    return self;
}
- (void)dispose {
    self.ready=NO;
    self.web.navigationDelegate=nil;
    [self.web stopLoading];
    [self.web removeFromSuperview];
    self.web=nil;
}
- (void)finish:(id)value error:(NSString *)error {
    CloudReply reply=self.pending;
    self.pending=nil;
    self.body=nil;
    if (self.sheet) {
        [self.sheet dismissViewControllerAnimated:YES completion:nil];
        self.sheet=nil;
    }
    if (reply) reply(value,error);
}
- (void)cancel {
    [self dispose];
    [self finish:nil error:@"cancelled"];
}
- (void)forget {
    [self dispose];
    NSUserDefaults *prefs=NSUserDefaults.standardUserDefaults;
    [prefs setBool:YES forKey:@"clearSession"];
    self.clearing=YES;
    [WKWebsiteDataStore.defaultDataStore removeDataOfTypes:WKWebsiteDataStore.allWebsiteDataTypes modifiedSince:NSDate.distantPast completionHandler:^{
        self.clearing=NO;
        [prefs removeObjectForKey:@"clearSession"];
        [self finish:@{@"status":@204} error:nil];
    }];
}
- (BOOL)trusted:(NSURL *)url {
    return [url.absoluteString isEqual:[self.origin stringByAppendingString:@"/session.html"]];
}
- (void)performSync {
    WKWebView *web=self.web;
    if (!self.pending || !self.ready || ![self trusted:web.URL]) return;
    NSUInteger serial=self.serial;
    NSString *code=[self.script stringByAppendingString:@"\nreturn await sendProgress(origin,body)"];
    [web callAsyncJavaScript:code arguments:@{@"origin":self.origin,@"body":self.body?:@""} inFrame:nil inContentWorld:WKContentWorld.defaultClientWorld completionHandler:^(id result,NSError *error){
        if (web!=self.web || serial!=self.serial || !self.pending) return;
        if (error || ![result isKindOfClass:NSDictionary.class]) {
            [self dispose]; [self finish:nil error:@"network"]; return;
        }
        if ([result[@"status"] integerValue]==401) [self dispose];
        else [web removeFromSuperview];
        [self finish:result error:nil];
    }];
}
- (void)userContentController:(WKUserContentController *)controller didReceiveScriptMessage:(WKScriptMessage *)m replyHandler:(CloudReply)reply {
    if (!m.frameInfo.isMainFrame || !m.frameInfo.request.URL.isFileURL || ![m.body isKindOfClass:NSDictionary.class] || !self.origin.length || !self.script.length) {reply(nil,@"unavailable");return;}
    NSString *op=m.body[@"op"];
    BOOL login=[op isEqual:@"login"];
    if (self.clearing) {reply(nil,@"busy");return;}
    if ([op isEqual:@"logout"]) {
        [self cancel]; self.pending=reply; [self forget]; return;
    }
    if (self.pending || (!login && ![op isEqual:@"sync"])) {reply(nil,@"busy");return;}
    if ([NSUserDefaults.standardUserDefaults boolForKey:@"clearSession"]) {
        [self forget]; reply(nil,@"signed out");return;
    }
    self.pending=reply;
    NSUInteger serial=++self.serial;
    self.body=(!login && [m.body[@"body"] isKindOfClass:NSString.class])?m.body[@"body"]:nil;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)((login?360:28)*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
        if (self.pending && self.serial==serial && !self.clearing) [self cancel];
    });
    if (!login && self.ready) { [self performSync];return; }
    [self dispose];
    WKWebView *web=[[WKWebView alloc] initWithFrame:self.owner.view.bounds configuration:[WKWebViewConfiguration new]];
    self.web=web;
    web.navigationDelegate=self;
    if (login) {
        UIViewController *page=[UIViewController new];
        page.view=web;
        page.title=@"Sign in";
        page.navigationItem.leftBarButtonItem=[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self action:@selector(cancel)];
        self.sheet=[[UINavigationController alloc] initWithRootViewController:page];
        self.sheet.modalInPresentation=YES;
        [self.owner presentViewController:self.sheet animated:YES completion:nil];
    }
    NSString *path=login?@"/signin-with-chatgpt?return_to=%2Fsession.html":@"/session.html";
    NSURL *target=[NSURL URLWithString:[self.origin stringByAppendingString:path]];
    [web loadRequest:[NSURLRequest requestWithURL:target cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:login?90:14]];
}
- (void)webView:(WKWebView *)web decidePolicyForNavigationAction:(WKNavigationAction *)action decisionHandler:(void (^)(WKNavigationActionPolicy))handler {
    NSURL *url=action.request.URL;
    BOOL secure=[url.scheme isEqual:@"https"] && !url.user && !url.password;
#if TARGET_OS_SIMULATOR
    if ([url.host isEqual:@"127.0.0.1"] && [url.scheme isEqual:@"http"]) secure=YES;
#endif
    BOOL main=!action.targetFrame || action.targetFrame.isMainFrame;
    BOOL ok=secure && (self.sheet || [self trusted:url]);
    if (!main) ok=secure || [url.scheme isEqual:@"about"];
    if (!action.targetFrame && ok) {handler(WKNavigationActionPolicyCancel);[web loadRequest:action.request];return;}
    handler(ok?WKNavigationActionPolicyAllow:WKNavigationActionPolicyCancel);
    if (main && !ok) {[self dispose];[self finish:@{@"status":@401} error:nil];}
}
- (void)webView:(WKWebView *)web didCommitNavigation:(WKNavigation *)nav {
    self.sheet.topViewController.title=web.URL.host;
}
- (void)webView:(WKWebView *)web didFinishNavigation:(WKNavigation *)nav {
    if ([self trusted:web.URL]) {self.ready=YES; [self performSync];}
    else if (!self.sheet) {[self dispose];[self finish:@{@"status":@401} error:nil];}
    else if ([web.URL.absoluteString isEqual:[self.origin stringByAppendingString:@"/"]])
        [web loadRequest:[NSURLRequest requestWithURL:[NSURL URLWithString:[self.origin stringByAppendingString:@"/session.html"]]]];
}
- (void)webView:(WKWebView *)web didFailProvisionalNavigation:(WKNavigation *)nav withError:(NSError *)error {
    if (web==self.web && error.code!=NSURLErrorCancelled) {[self dispose];[self finish:nil error:@"network"];}
}
- (void)webView:(WKWebView *)web didFailNavigation:(WKNavigation *)nav withError:(NSError *)error {
    [self webView:web didFailProvisionalNavigation:nav withError:error];
}
- (void)webViewWebContentProcessDidTerminate:(WKWebView *)web {
    [self dispose];[self finish:nil error:@"network"];
}
@end

static NSURL *stateFile(void) {
    NSURL *dir=[NSFileManager.defaultManager URLForDirectory:NSApplicationSupportDirectory inDomain:NSUserDomainMask appropriateForURL:nil create:YES error:nil];
    return [dir URLByAppendingPathComponent:@"practice.json"];
}

@interface OfflineController : UIViewController <WKScriptMessageHandler, WKNavigationDelegate, AVSpeechSynthesizerDelegate>
@property (nonatomic,strong) Portal *portal;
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
    self.portal=[Portal new];
    self.portal.owner=self;
    [content addScriptMessageHandlerWithReply:self.portal contentWorld:WKContentWorld.pageWorld name:@"cloud"];
    configuration.websiteDataStore=WKWebsiteDataStore.nonPersistentDataStore;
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
    WKUserContentController *content=self.browser.configuration.userContentController;
    [content removeAllUserScripts];
    NSString *saved = [NSString stringWithContentsOfURL:stateFile() encoding:NSUTF8StringEncoding error:nil] ?: [NSUserDefaults.standardUserDefaults stringForKey:@"trainer.v1"];
    if (saved.length) {
        NSData *data = [NSJSONSerialization dataWithJSONObject:@[saved] options:0 error:nil];
        NSString *json = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
        if (json) {
            NSString *source = [NSString stringWithFormat:@"window.savedTraining=(%@)[0];",json];
            WKUserScript *initial = [[WKUserScript alloc] initWithSource:source injectionTime:WKUserScriptInjectionTimeAtDocumentStart forMainFrameOnly:YES];
            [content addUserScript:initial];
        }
    }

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
        if ([state isKindOfClass:NSString.class]) {
            NSData *data=[state dataUsingEncoding:NSUTF8StringEncoding];
            if ([data writeToURL:stateFile() options:NSDataWritingAtomic|NSDataWritingFileProtectionCompleteUntilFirstUserAuthentication error:nil])
                [NSUserDefaults.standardUserDefaults removeObjectForKey:@"trainer.v1"];
            else [self.browser evaluateJavaScript:@"window.storageFailed?.()" completionHandler:nil];
        }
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
- (void)sceneDidBecomeActive:(UIScene *)scene {
    OfflineController *root = (OfflineController *)self.window.rootViewController;
    [root.browser evaluateJavaScript:@"window.resumeSync?.()" completionHandler:nil];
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
