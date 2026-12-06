from pathlib import Path
from hashlib import sha1
from xml.sax.saxutils import escape

root = Path(__file__).resolve().parent.parent
project = root / 'ZetamacVoice.xcodeproj'
project.mkdir(exist_ok=True)

def identifier(value): return sha1(value.encode()).hexdigest()[:24].upper()
def quote(value): return '"' + value.replace('\\', '\\\\').replace('"', '\\"') + '"'
def ref(value): return identifier(value)
objects = []
def obj(key, fields): objects.append(f'\t\t{ref(key)} = {{ {fields} }};')
def seq(values): return '(' + ', '.join(values) + (',' if values else '') + ')'

app_sources = ['ZetamacVoiceApp.swift', 'PracticeModel.swift', 'SpeechPlayer.swift', 'NaturalSpeech.swift', 'RootView.swift', 'SettingsView.swift', 'FeedbackPlayer.swift', 'ProgressViews.swift', 'ComfortKeypad.swift', 'Themes.swift', 'OpenAITTSView.swift', 'OpenAISpeech.swift', 'QuestionFlow.swift']
for filename in app_sources:
    obj('file:'+filename, f'isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = {quote(filename)}; sourceTree = "<group>";')
    obj('build:'+filename, f'isa = PBXBuildFile; fileRef = {ref("file:"+filename)};')
obj('file:Core', 'isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = ArithmeticCore.swift; sourceTree = "<group>";')
obj('build:Core', f'isa = PBXBuildFile; fileRef = {ref("file:Core")};')
obj('file:UI', 'isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = ZetamacVoiceUITests.swift; sourceTree = "<group>";')
obj('build:UI', f'isa = PBXBuildFile; fileRef = {ref("file:UI")};')
app_resources = [('Assets.xcassets', 'folder.assetcatalog'), ('PrivacyInfo.xcprivacy', 'text.xml'),
                 ('VoiceModel', 'folder'), ('OpenAITTSCatalog.json', 'text.json'),
                 ('OpenAIFMPresets-LICENSE.txt', 'text'), ('MarinCalm.pcm', 'file'),
                 ('MarinCalm.json', 'text.json')]
for filename, kind in app_resources + [('Info.plist', 'text.plist.xml')]:
    obj('file:'+filename, f'isa = PBXFileReference; lastKnownFileType = {kind}; path = {quote(filename)}; sourceTree = "<group>";')
    if filename != 'Info.plist': obj('build:'+filename, f'isa = PBXBuildFile; fileRef = {ref("file:"+filename)};')
obj('product:app', 'isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = ZetamacVoice.app; sourceTree = BUILT_PRODUCTS_DIR;')
obj('product:ui', 'isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = ZetamacVoiceUITests.xctest; sourceTree = BUILT_PRODUCTS_DIR;')
obj('group:app', f'isa = PBXGroup; children = {seq([ref("file:"+x) for x in app_sources+["Info.plist"]+[name for name, _ in app_resources]])}; path = App; sourceTree = "<group>";')
obj('group:core', f'isa = PBXGroup; children = ({ref("file:Core")},); path = Core; sourceTree = "<group>";')
obj('group:ui', f'isa = PBXGroup; children = ({ref("file:UI")},); path = UITests; sourceTree = "<group>";')
obj('group:products', f'isa = PBXGroup; children = ({ref("product:app")}, {ref("product:ui")},); name = Products; sourceTree = "<group>";')
obj('group:root', f'isa = PBXGroup; children = ({ref("group:app")}, {ref("group:core")}, {ref("group:ui")}, {ref("group:products")},); sourceTree = "<group>";')
obj('sources:app', f'isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = {seq([ref("build:"+x) for x in app_sources]+[ref("build:Core")])}; runOnlyForDeploymentPostprocessing = 0;')
obj('resources:app', f'isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = {seq([ref("build:"+name) for name, _ in app_resources])}; runOnlyForDeploymentPostprocessing = 0;')
obj('package:sherpa', 'isa = XCRemoteSwiftPackageReference; repositoryURL = "https://github.com/k2-fsa/sherpa-onnx"; requirement = { kind = exactVersion; version = 2.0.3; };')
obj('product:sherpa', f'isa = XCSwiftPackageProductDependency; package = {ref("package:sherpa")}; productName = "sherpa-onnx";')
obj('build:sherpa', f'isa = PBXBuildFile; productRef = {ref("product:sherpa")};')
obj('frameworks:app', f'isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = ({ref("build:sherpa")},); runOnlyForDeploymentPostprocessing = 0;')
obj('sources:ui', f'isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = ({ref("build:UI")},); runOnlyForDeploymentPostprocessing = 0;')
obj('resources:ui', 'isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0;')
obj('frameworks:ui', 'isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0;')
obj('proxy:app', f'isa = PBXContainerItemProxy; containerPortal = {ref("project")}; proxyType = 1; remoteGlobalIDString = {ref("target:app")}; remoteInfo = ZetamacVoice;')
obj('dependency:app', f'isa = PBXTargetDependency; target = {ref("target:app")}; targetProxy = {ref("proxy:app")};')
obj('target:app', f'isa = PBXNativeTarget; buildConfigurationList = {ref("configs:app")}; buildPhases = ({ref("sources:app")}, {ref("frameworks:app")}, {ref("resources:app")},); buildRules = (); dependencies = (); name = ZetamacVoice; packageProductDependencies = ({ref("product:sherpa")},); productName = ZetamacVoice; productReference = {ref("product:app")}; productType = "com.apple.product-type.application";')
obj('target:ui', f'isa = PBXNativeTarget; buildConfigurationList = {ref("configs:ui")}; buildPhases = ({ref("sources:ui")}, {ref("frameworks:ui")}, {ref("resources:ui")},); buildRules = (); dependencies = ({ref("dependency:app")},); name = ZetamacVoiceUITests; productName = ZetamacVoiceUITests; productReference = {ref("product:ui")}; productType = "com.apple.product-type.bundle.ui-testing";')

common = {'CLANG_ENABLE_MODULES':'YES', 'IPHONEOS_DEPLOYMENT_TARGET':'17.0', 'SDKROOT':'iphoneos',
          'SWIFT_VERSION':'5.0', 'ENABLE_USER_SCRIPT_SANDBOXING':'YES', 'SWIFT_STRICT_CONCURRENCY':'targeted'}
app = {'ASSETCATALOG_COMPILER_APPICON_NAME':'AppIcon', 'CODE_SIGN_STYLE':'Automatic',
       'ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES':'AppIconOcean AppIconViolet AppIconSunset AppIconMidnight',
       'CURRENT_PROJECT_VERSION':'10', 'GENERATE_INFOPLIST_FILE':'NO', 'INFOPLIST_FILE':'App/Info.plist',
       'LD_RUNPATH_SEARCH_PATHS':'$(inherited) @executable_path/Frameworks', 'MARKETING_VERSION':'1.7.1',
       'PRODUCT_BUNDLE_IDENTIFIER':'app.zetamacvoice.practice', 'PRODUCT_NAME':'$(TARGET_NAME)',
       'SUPPORTED_PLATFORMS':'iphoneos iphonesimulator', 'SUPPORTS_MACCATALYST':'NO',
       'SWIFT_EMIT_LOC_STRINGS':'NO', 'TARGETED_DEVICE_FAMILY':'1'}
ui = {'CODE_SIGN_STYLE':'Automatic', 'GENERATE_INFOPLIST_FILE':'YES', 'PRODUCT_BUNDLE_IDENTIFIER':'app.zetamacvoice.practice.UITests',
      'PRODUCT_NAME':'$(TARGET_NAME)', 'TARGETED_DEVICE_FAMILY':'1', 'TEST_TARGET_NAME':'ZetamacVoice',
      'SUPPORTED_PLATFORMS':'iphoneos iphonesimulator'}
for scope, settings in [('project', common), ('app', app), ('ui', ui)]:
    for config in ['Debug','Release']:
        values = dict(settings)
        values['SWIFT_OPTIMIZATION_LEVEL'] = '-Onone' if config == 'Debug' else '-O'
        if config == 'Debug':
            values['ENABLE_TESTABILITY'] = 'YES'
            values['DEBUG_INFORMATION_FORMAT'] = 'dwarf'
            if scope == 'project':
                values['SWIFT_ACTIVE_COMPILATION_CONDITIONS'] = '$(inherited) DEBUG'
        else:
            values['DEBUG_INFORMATION_FORMAT'] = 'dwarf-with-dsym'
        obj(scope+':'+config, f'isa = XCBuildConfiguration; buildSettings = {{ '+ ' '.join(f'{k} = {quote(v)};' for k,v in values.items()) + f' }}; name = {config};')
    obj('configs:'+scope, f'isa = XCConfigurationList; buildConfigurations = ({ref(scope+":Debug")}, {ref(scope+":Release")},); defaultConfigurationIsVisible = 0; defaultConfigurationName = Release;')
obj('project', f'isa = PBXProject; attributes = {{ BuildIndependentTargetsInParallel = YES; LastUpgradeCheck = 1600; TargetAttributes = {{ {ref("target:app")} = {{ CreatedOnToolsVersion = 16.0; }}; {ref("target:ui")} = {{ CreatedOnToolsVersion = 16.0; TestTargetID = {ref("target:app")}; }}; }}; }}; buildConfigurationList = {ref("configs:project")}; compatibilityVersion = "Xcode 14.0"; developmentRegion = en; hasScannedForEncodings = 0; knownRegions = (en, Base,); mainGroup = {ref("group:root")}; packageReferences = ({ref("package:sherpa")},); productRefGroup = {ref("group:products")}; projectDirPath = ""; projectRoot = ""; targets = ({ref("target:app")}, {ref("target:ui")},);')
text = '// !$*UTF8*$!\n{ archiveVersion = 1; classes = {}; objectVersion = 56; objects = {\n' + '\n'.join(objects) + '\n}; rootObject = '+ref('project')+'; }\n'
with (project/'project.pbxproj').open('w', encoding='utf-8', newline='\n') as f: f.write(text)

scheme_dir = project/'xcshareddata/xcschemes'
scheme_dir.mkdir(parents=True, exist_ok=True)
def buildable(target, name):
    return f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{ref(target)}" BuildableName="{name}" BlueprintName="{name.split(".")[0]}" ReferencedContainer="container:ZetamacVoice.xcodeproj"/>'
app_ref = buildable('target:app','ZetamacVoice.app')
ui_ref = buildable('target:ui','ZetamacVoiceUITests.xctest')
scheme = f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="1600" version="1.3">
<BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries>
<BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">{app_ref}</BuildActionEntry>
<BuildActionEntry buildForTesting="YES" buildForRunning="NO" buildForProfiling="NO" buildForArchiving="NO" buildForAnalyzing="NO">{ui_ref}</BuildActionEntry>
</BuildActionEntries></BuildAction>
<TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES"><Testables><TestableReference skipped="NO">{ui_ref}</TestableReference></Testables><MacroExpansion>{app_ref}</MacroExpansion></TestAction>
<LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" allowLocationSimulation="NO"><BuildableProductRunnable runnableDebuggingMode="0">{app_ref}</BuildableProductRunnable></LaunchAction>
<ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" savedToolIdentifier="" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES"><BuildableProductRunnable runnableDebuggingMode="0">{app_ref}</BuildableProductRunnable></ProfileAction>
<AnalyzeAction buildConfiguration="Debug"/><ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="NO"/>
</Scheme>
'''
with (scheme_dir/'ZetamacVoice.xcscheme').open('w', encoding='utf-8', newline='\n') as f: f.write(scheme)
print('Created Xcode project and shared app/UI-test scheme.')
