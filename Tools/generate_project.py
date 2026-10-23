#!/usr/bin/env python3
"""Generate an Xcode project without third-party dependencies; core is a local Swift package."""
from pathlib import Path
import hashlib
root=Path(__file__).resolve().parents[1]
def ident(s):return hashlib.sha256(s.encode()).hexdigest()[:24].upper()
objects=[]
def obj(key,body): objects.append(f'{ident(key)} = {{ {body} }};');return ident(key)
def refs(keys):return '('+','.join(ident(k) for k in keys)+',)'
filekeys=[]; buildkeys={}; resources=[]; iosresources=[]
for platform,folder in [('mac','LingoholismMac'),('ios','LingoholismiOS')]:
 buildkeys[platform]=[]
 for path in sorted((root/'Sources'/folder).glob('*.swift')):
  rel=str(path.relative_to(root)); key='file'+rel;filekeys.append(key)
  obj(key,f'isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = "{rel}"; sourceTree = SOURCE_ROOT;')
  build='build'+rel;obj(build,f'isa = PBXBuildFile; fileRef = {ident(key)};');buildkeys[platform].append(build)
for path in ['DictionaryData/ecdict.sqlite','Resources/ECDICT-LICENSE.txt','Resources/dictionary-manifest.json','Resources/Lingoholism.icns']:
 key='file'+path;filekeys.append(key);obj(key,f'isa = PBXFileReference; lastKnownFileType = file; path = "{path}"; sourceTree = SOURCE_ROOT;')
 build='build'+path;resources.append(build);obj(build,f'isa = PBXBuildFile; fileRef = {ident(key)};')
for path in ['DictionaryData/ecdict.sqlite','Resources/ECDICT-LICENSE.txt','Resources/dictionary-manifest.json','Resources/iOSAssets.xcassets']:
 key='file'+path
 if key not in filekeys:
  filekeys.append(key);obj(key,f'isa = PBXFileReference; lastKnownFileType = folder.assetcatalog; path = "{path}"; sourceTree = SOURCE_ROOT;')
 build='iosbuild'+path;iosresources.append(build);obj(build,f'isa = PBXBuildFile; fileRef = {ident(key)};')
obj('keychainServiceFile','isa = PBXFileReference; explicitFileType = "wrapper.xpc-service"; path = "build/KeychainService.xpc"; sourceTree = SOURCE_ROOT;')
filekeys.append('keychainServiceFile')
obj('keychainServiceBuild',f'isa = PBXBuildFile; fileRef = {ident("keychainServiceFile")};')
obj('embedKeychain',f'isa = PBXCopyFilesBuildPhase; buildActionMask = 2147483647; dstPath = "$(CONTENTS_FOLDER_PATH)/XPCServices"; dstSubfolderSpec = 16; files = {refs(["keychainServiceBuild"])}; runOnlyForDeploymentPostprocessing = 0; name = "Embed Keychain Service";')
obj('package','isa = XCLocalSwiftPackageReference; relativePath = .;')
for p in ['mac','ios']:
 obj('product'+p,f'isa = PBXFileReference; explicitFileType = wrapper.application; path = "Lingoholism{ "" if p=="mac" else "iOS" }.app"; sourceTree = BUILT_PRODUCTS_DIR;')
 obj('dependency'+p,f'isa = XCSwiftPackageProductDependency; package = {ident("package")}; productName = LingoCore;')
 obj('link'+p,f'isa = PBXBuildFile; productRef = {ident("dependency"+p)};')
 obj('sources'+p,f'isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = {refs(buildkeys[p])}; runOnlyForDeploymentPostprocessing = 0;')
 obj('resources'+p,f'isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = {refs(resources if p=="mac" else iosresources)}; runOnlyForDeploymentPostprocessing = 0;')
 obj('frameworks'+p,f'isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = {refs(["link"+p])}; runOnlyForDeploymentPostprocessing = 0;')
 configs=[]
 for config in ['Debug','Release']:
  key=p+config;configs.append(key)
  settings={'PRODUCT_NAME':'Lingoholism' if p=='mac' else 'LingoholismiOS','PRODUCT_BUNDLE_IDENTIFIER':'com.slade2.lingoholism.mac.v1' if p=='mac' else 'com.slade2.lingoholism.ios.v1','ONLY_ACTIVE_ARCH':'YES' if config=='Debug' else 'NO','SWIFT_VERSION':'5.0','GENERATE_INFOPLIST_FILE':'YES','MARKETING_VERSION':'0.1.0','CURRENT_PROJECT_VERSION':'1','CODE_SIGN_STYLE':'Automatic','ENABLE_APP_SANDBOX':'YES','ENABLE_HARDENED_RUNTIME':'YES','INFOPLIST_KEY_LSApplicationCategoryType':'public.app-category.education'}
  if p=='mac':settings.update(SDKROOT='macosx',MACOSX_DEPLOYMENT_TARGET='14.0',CODE_SIGN_STYLE='Manual',CODE_SIGN_IDENTITY='0EEE41C8B2328176C2A3AE2A1E805F97BD274857',CODE_SIGNING_REQUIRED='YES',CODE_SIGN_INJECT_BASE_ENTITLEMENTS='NO',ENABLE_DEBUG_DYLIB='NO',CODE_SIGN_ENTITLEMENTS='Resources/LingoholismMac.entitlements',INFOPLIST_KEY_NSPrincipalClass='NSApplication',GENERATE_INFOPLIST_FILE='NO',INFOPLIST_FILE='Resources/LingoholismMac-Info.plist',SUPPORTED_PLATFORMS='macosx')
  else:
   for k in ['ENABLE_APP_SANDBOX','ENABLE_HARDENED_RUNTIME','INFOPLIST_KEY_LSApplicationCategoryType']:settings.pop(k,None)
   settings['SWIFT_ACTIVE_COMPILATION_CONDITIONS']='DEBUG' if config=='Debug' else ''
   settings.update(SUPPORTED_PLATFORMS='iphoneos iphonesimulator',SDKROOT='iphoneos',IPHONEOS_DEPLOYMENT_TARGET='17.0',TARGETED_DEVICE_FAMILY='1',GENERATE_INFOPLIST_FILE='NO',INFOPLIST_FILE='Resources/LingoholismiOS-Info.plist',ASSETCATALOG_COMPILER_APPICON_NAME='AppIcon',SUPPORTS_MACCATALYST='NO',SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD='NO',ENABLE_TESTABILITY='YES' if config=='Debug' else 'NO')
  obj(key,'isa = XCBuildConfiguration; name = '+config+'; buildSettings = { '+ ' '.join(f'{k} = "{v}";' for k,v in settings.items())+' };')
 obj('config'+p,f'isa = XCConfigurationList; buildConfigurations = {refs(configs)}; defaultConfigurationIsVisible = 0; defaultConfigurationName = Release;')
 obj('target'+p,f'isa = PBXNativeTarget; buildConfigurationList = {ident("config"+p)}; buildPhases = {refs(["sources"+p,"frameworks"+p,"resources"+p]+(["embedKeychain"] if p=="mac" else []))}; buildRules = (); dependencies = (); name = {"LingoholismMac" if p=="mac" else "LingoholismiOS"}; packageProductDependencies = {refs(["dependency"+p])}; productName = Lingoholism; productReference = {ident("product"+p)}; productType = "com.apple.product-type.application";')
# Hosted iOS core tests and real navigation UI tests. Neither embeds fixture media in the App.
testproducts=[]
for name,paths,ui in [
 ('LingoholismiOSTests',['Tests/LingoCoreTests/IOSFoundationTests.swift','Tests/LingoCoreTests/UserStoreMigrationTests.swift','Tests/LingoCoreTests/MediaCacheTests.swift','Tests/LingoCoreTests/ProgressiveMediaTests.swift','Tests/LingoCoreTests/PlayerIntegrationTests.swift','Tests/LingoCoreTests/PlaybackControlTests.swift','Tests/LingoCoreTests/LookupPlaybackSessionTests.swift','Tests/LingoCoreTests/KeychainTests.swift','Tests/LingoholismiOSTests/BundledDictionaryTests.swift','Tests/LingoholismiOSTests/AppPreferenceTests.swift','Tests/LingoCoreTests/ReviewParityTests.swift','Tests/LingoholismiOSTests/VocabularyReviewTests.swift'],False),
 ('LingoholismiOSUITests',['Tests/LingoholismiOSUITests/NavigationTests.swift'],True)]:
 testbuilds=[]
 for path in paths:
  key='file'+path;filekeys.append(key);obj(key,f'isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = "{path}"; sourceTree = SOURCE_ROOT;')
  build='build'+path;obj(build,f'isa = PBXBuildFile; fileRef = {ident(key)};');testbuilds.append(build)
 product='product'+name;testproducts.append(product)
 obj(product,f'isa = PBXFileReference; explicitFileType = wrapper.cfbundle; path = "{name}.xctest"; sourceTree = BUILT_PRODUCTS_DIR;')
 obj('sources'+name,f'isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = {refs(testbuilds)}; runOnlyForDeploymentPostprocessing = 0;')
 obj('resources'+name,'isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0;')
 links=[];products=[]
 if not ui:
  products=['dependency'+name];obj(products[0],f'isa = XCSwiftPackageProductDependency; package = {ident("package")}; productName = LingoCore;')
  links=['link'+name];obj(links[0],f'isa = PBXBuildFile; productRef = {ident(products[0])};')
 obj('frameworks'+name,f'isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = {refs(links) if links else "()"}; runOnlyForDeploymentPostprocessing = 0;')
 obj('proxy'+name,f'isa = PBXContainerItemProxy; containerPortal = {ident("project")}; proxyType = 1; remoteGlobalIDString = {ident("targetios")}; remoteInfo = LingoholismiOS;')
 obj('dependencytarget'+name,f'isa = PBXTargetDependency; target = {ident("targetios")}; targetProxy = {ident("proxy"+name)};')
 configs=[]
 for config in ['Debug','Release']:
  key=name+config;configs.append(key)
  settings={'PRODUCT_NAME':name,'PRODUCT_BUNDLE_IDENTIFIER':'com.slade2.lingoholism.ios.v1.'+name,'SWIFT_VERSION':'5.0','GENERATE_INFOPLIST_FILE':'YES','CODE_SIGN_STYLE':'Automatic','SDKROOT':'iphoneos','IPHONEOS_DEPLOYMENT_TARGET':'17.0','TARGETED_DEVICE_FAMILY':'1','SUPPORTED_PLATFORMS':'iphoneos iphonesimulator','LD_RUNPATH_SEARCH_PATHS':'$(inherited) @executable_path/Frameworks @loader_path/Frameworks'}
  # Match the host App: Debug tests must link the same active simulator architecture.
  settings['ONLY_ACTIVE_ARCH']='YES' if config=='Debug' else 'NO'
  if ui: settings.update(TEST_TARGET_NAME='LingoholismiOS')
  else: settings.update(TEST_HOST='$(BUILT_PRODUCTS_DIR)/LingoholismiOS.app/LingoholismiOS',BUNDLE_LOADER='$(TEST_HOST)')
  obj(key,'isa = XCBuildConfiguration; name = '+config+'; buildSettings = { '+' '.join(f'{k} = "{v}";' for k,v in settings.items())+' };')
 obj('config'+name,f'isa = XCConfigurationList; buildConfigurations = {refs(configs)}; defaultConfigurationIsVisible = 0; defaultConfigurationName = Release;')
 obj('target'+name,f'isa = PBXNativeTarget; buildConfigurationList = {ident("config"+name)}; buildPhases = {refs(["sources"+name,"frameworks"+name,"resources"+name])}; buildRules = (); dependencies = {refs(["dependencytarget"+name])}; name = {name}; packageProductDependencies = {refs(products) if products else "()"}; productName = {name}; productReference = {ident(product)}; productType = "com.apple.product-type.bundle.{"ui-testing" if ui else "unit-test"}";')
obj('products',f'isa = PBXGroup; children = {refs(["productmac","productios"]+testproducts)}; name = Products; sourceTree = "<group>";')
obj('rootgroup',f'isa = PBXGroup; children = {refs(filekeys+["products"])}; sourceTree = "<group>";')
for config in ['Debug','Release']:
 obj('project'+config,f'isa = XCBuildConfiguration; name = {config}; buildSettings = {{ CLANG_ENABLE_MODULES = YES; SWIFT_OPTIMIZATION_LEVEL = "{ "-Onone" if config=="Debug" else "-O" }"; }};')
obj('projectconfig',f'isa = XCConfigurationList; buildConfigurations = {refs(["projectDebug","projectRelease"])}; defaultConfigurationIsVisible = 0; defaultConfigurationName = Release;')
obj('project',f'isa = PBXProject; attributes = {{ LastUpgradeCheck = 2600; }}; buildConfigurationList = {ident("projectconfig")}; compatibilityVersion = "Xcode 14.0"; developmentRegion = en; knownRegions = (en,Base,); mainGroup = {ident("rootgroup")}; productRefGroup = {ident("products")}; projectDirPath = ""; projectRoot = ""; packageReferences = {refs(["package"])}; targets = {refs(["targetmac","targetios","targetLingoholismiOSTests","targetLingoholismiOSUITests"])};')
project=root/'Lingoholism.xcodeproj';project.mkdir(exist_ok=True)
(project/'project.pbxproj').write_text('// !$*UTF8*$!\n{ archiveVersion = 1; classes = {}; objectVersion = 56; objects = {\n'+'\n'.join(objects)+f'\n}}; rootObject = {ident("project")}; }}\n')
schemes=project/'xcshareddata/xcschemes';schemes.mkdir(parents=True,exist_ok=True)
for p,name in [('mac','LingoholismMac'),('ios','LingoholismiOS')]:
 tests=''
 if p=='ios':
  tests='<TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES"><Testables>'
  for testname in ['LingoholismiOSTests','LingoholismiOSUITests']:
   tests+=f'<TestableReference skipped="NO" parallelizable="NO"><BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{ident("target"+testname)}" BuildableName="{testname}.xctest" BlueprintName="{testname}" ReferencedContainer="container:Lingoholism.xcodeproj"/></TestableReference>'
  tests+='</Testables></TestAction>'
 (schemes/(name+'.xcscheme')).write_text(f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="2600" version="1.3"><BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries><BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES"><BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{ident('target'+p)}" BuildableName="{'Lingoholism' if p=='mac' else 'LingoholismiOS'}.app" BlueprintName="{name}" ReferencedContainer="container:Lingoholism.xcodeproj"/></BuildActionEntry></BuildActionEntries></BuildAction>{tests}<LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" debugServiceExtension="internal" allowLocationSimulation="YES"><BuildableProductRunnable runnableDebuggingMode="0"><BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{ident('target'+p)}" BuildableName="{'Lingoholism' if p=='mac' else 'LingoholismiOS'}.app" BlueprintName="{name}" ReferencedContainer="container:Lingoholism.xcodeproj"/></BuildableProductRunnable></LaunchAction></Scheme>''')
print(project)
