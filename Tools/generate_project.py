#!/usr/bin/env python3
"""Generate an Xcode project without third-party dependencies; core is a local Swift package."""
from pathlib import Path
import hashlib
root=Path(__file__).resolve().parents[1]
def ident(s):return hashlib.sha256(s.encode()).hexdigest()[:24].upper()
objects=[]
def obj(key,body): objects.append(f'{ident(key)} = {{ {body} }};');return ident(key)
def refs(keys):return '('+','.join(ident(k) for k in keys)+',)'
filekeys=[]; buildkeys={}; resources=[]
for platform,folder in [('mac','LingoholismMac'),('ios','LingoholismiOS')]:
 buildkeys[platform]=[]
 for path in sorted((root/'Sources'/folder).glob('*.swift')):
  rel=str(path.relative_to(root)); key='file'+rel;filekeys.append(key)
  obj(key,f'isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = "{rel}"; sourceTree = SOURCE_ROOT;')
  build='build'+rel;obj(build,f'isa = PBXBuildFile; fileRef = {ident(key)};');buildkeys[platform].append(build)
for path in ['DictionaryData/ecdict.sqlite','Resources/ECDICT-LICENSE.txt','Resources/dictionary-manifest.json','Resources/Lingoholism.icns']:
 key='file'+path;filekeys.append(key);obj(key,f'isa = PBXFileReference; lastKnownFileType = file; path = "{path}"; sourceTree = SOURCE_ROOT;')
 build='build'+path;resources.append(build);obj(build,f'isa = PBXBuildFile; fileRef = {ident(key)};')
obj('package','isa = XCLocalSwiftPackageReference; relativePath = .;')
for p in ['mac','ios']:
 obj('product'+p,f'isa = PBXFileReference; explicitFileType = wrapper.application; path = "Lingoholism{ "" if p=="mac" else "iOS" }.app"; sourceTree = BUILT_PRODUCTS_DIR;')
 obj('dependency'+p,f'isa = XCSwiftPackageProductDependency; package = {ident("package")}; productName = LingoCore;')
 obj('link'+p,f'isa = PBXBuildFile; productRef = {ident("dependency"+p)};')
 obj('sources'+p,f'isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = {refs(buildkeys[p])}; runOnlyForDeploymentPostprocessing = 0;')
 obj('resources'+p,f'isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = {refs(resources) if p=="mac" else "()"}; runOnlyForDeploymentPostprocessing = 0;')
 obj('frameworks'+p,f'isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = {refs(["link"+p])}; runOnlyForDeploymentPostprocessing = 0;')
 configs=[]
 for config in ['Debug','Release']:
  key=p+config;configs.append(key)
  settings={'PRODUCT_NAME':'Lingoholism' if p=='mac' else 'LingoholismiOS','PRODUCT_BUNDLE_IDENTIFIER':'com.slade2.lingoholism.mac.v1' if p=='mac' else 'com.slade2.lingoholism.ios.v1','ONLY_ACTIVE_ARCH':'YES' if config=='Debug' else 'NO','SWIFT_VERSION':'5.0','GENERATE_INFOPLIST_FILE':'YES','MARKETING_VERSION':'0.1.0','CURRENT_PROJECT_VERSION':'1','CODE_SIGN_STYLE':'Automatic','ENABLE_APP_SANDBOX':'YES','ENABLE_HARDENED_RUNTIME':'YES','INFOPLIST_KEY_LSApplicationCategoryType':'public.app-category.education'}
  if p=='mac':settings.update(SDKROOT='macosx',MACOSX_DEPLOYMENT_TARGET='14.0',CODE_SIGN_STYLE='Manual',CODE_SIGN_IDENTITY='0EEE41C8B2328176C2A3AE2A1E805F97BD274857',CODE_SIGNING_REQUIRED='YES',CODE_SIGN_INJECT_BASE_ENTITLEMENTS='NO',ENABLE_DEBUG_DYLIB='NO',CODE_SIGN_ENTITLEMENTS='Resources/LingoholismMac.entitlements',INFOPLIST_KEY_NSPrincipalClass='NSApplication',GENERATE_INFOPLIST_FILE='NO',INFOPLIST_FILE='Resources/LingoholismMac-Info.plist',SUPPORTED_PLATFORMS='macosx')
  else:settings.update(SUPPORTED_PLATFORMS='iphoneos iphonesimulator',SDKROOT='iphoneos',IPHONEOS_DEPLOYMENT_TARGET='17.0',TARGETED_DEVICE_FAMILY='1,2',INFOPLIST_KEY_UILaunchScreen_Generation='YES',INFOPLIST_KEY_UIApplicationSceneManifest_Generation='YES')
  obj(key,'isa = XCBuildConfiguration; name = '+config+'; buildSettings = { '+ ' '.join(f'{k} = "{v}";' for k,v in settings.items())+' };')
 obj('config'+p,f'isa = XCConfigurationList; buildConfigurations = {refs(configs)}; defaultConfigurationIsVisible = 0; defaultConfigurationName = Release;')
 obj('target'+p,f'isa = PBXNativeTarget; buildConfigurationList = {ident("config"+p)}; buildPhases = {refs(["sources"+p,"frameworks"+p,"resources"+p])}; buildRules = (); dependencies = (); name = {"LingoholismMac" if p=="mac" else "LingoholismiOS"}; packageProductDependencies = {refs(["dependency"+p])}; productName = Lingoholism; productReference = {ident("product"+p)}; productType = "com.apple.product-type.application";')
obj('products',f'isa = PBXGroup; children = {refs(["productmac","productios"])}; name = Products; sourceTree = "<group>";')
obj('rootgroup',f'isa = PBXGroup; children = {refs(filekeys+["products"])}; sourceTree = "<group>";')
for config in ['Debug','Release']:
 obj('project'+config,f'isa = XCBuildConfiguration; name = {config}; buildSettings = {{ CLANG_ENABLE_MODULES = YES; SWIFT_OPTIMIZATION_LEVEL = "{ "-Onone" if config=="Debug" else "-O" }"; }};')
obj('projectconfig',f'isa = XCConfigurationList; buildConfigurations = {refs(["projectDebug","projectRelease"])}; defaultConfigurationIsVisible = 0; defaultConfigurationName = Release;')
obj('project',f'isa = PBXProject; attributes = {{ LastUpgradeCheck = 2600; }}; buildConfigurationList = {ident("projectconfig")}; compatibilityVersion = "Xcode 14.0"; developmentRegion = en; knownRegions = (en,Base,); mainGroup = {ident("rootgroup")}; productRefGroup = {ident("products")}; projectDirPath = ""; projectRoot = ""; packageReferences = {refs(["package"])}; targets = {refs(["targetmac","targetios"])};')
project=root/'Lingoholism.xcodeproj';project.mkdir(exist_ok=True)
(project/'project.pbxproj').write_text('// !$*UTF8*$!\n{ archiveVersion = 1; classes = {}; objectVersion = 56; objects = {\n'+'\n'.join(objects)+f'\n}}; rootObject = {ident("project")}; }}\n')
schemes=project/'xcshareddata/xcschemes';schemes.mkdir(parents=True,exist_ok=True)
for p,name in [('mac','LingoholismMac'),('ios','LingoholismiOS')]:
 (schemes/(name+'.xcscheme')).write_text(f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="2600" version="1.3"><BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries><BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES"><BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{ident('target'+p)}" BuildableName="{'Lingoholism' if p=='mac' else 'LingoholismiOS'}.app" BlueprintName="{name}" ReferencedContainer="container:Lingoholism.xcodeproj"/></BuildActionEntry></BuildActionEntries></BuildAction><LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" debugServiceExtension="internal" allowLocationSimulation="YES"><BuildableProductRunnable runnableDebuggingMode="0"><BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{ident('target'+p)}" BuildableName="{'Lingoholism' if p=='mac' else 'LingoholismiOS'}.app" BlueprintName="{name}" ReferencedContainer="container:Lingoholism.xcodeproj"/></BuildableProductRunnable></LaunchAction></Scheme>''')
print(project)
