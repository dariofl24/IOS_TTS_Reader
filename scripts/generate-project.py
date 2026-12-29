#!/usr/bin/env python3
"""Generate the checked-in Xcode project without an XcodeGen dependency."""
import hashlib
import pathlib
ROOT = pathlib.Path(__file__).resolve().parent.parent
objects = {}
def ident(name): return hashlib.sha1(name.encode()).hexdigest()[:24].upper()
def add(object_name, isa, **values):
    key = ident(object_name)
    objects[key] = dict(isa=isa, **values)
    return key

def encode(value, depth=0):
    tab = '\t' * depth
    if isinstance(value, dict):
        return '{\n' + ''.join('\t'*(depth+1)+encode(str(k))+' = '+encode(v,depth+1)+';\n' for k,v in value.items()) + tab + '}'
    if isinstance(value, list):
        return '(\n' + ''.join('\t'*(depth+1)+encode(v,depth+1)+',\n' for v in value) + tab + ')'
    return '"' + str(value).replace('\\','\\\\').replace('"','\\"').replace('\n','\\n') + '"'

app_sources = sorted((ROOT/'PhononReader').glob('*.swift'))
test_sources = sorted((ROOT/'PhononReaderUITests').glob('*.swift'))
app_files = [add('app-file-'+p.name, 'PBXFileReference', lastKnownFileType='sourcecode.swift', path=p.name, sourceTree='<group>') for p in app_sources]
test_files = [add('test-file-'+p.name, 'PBXFileReference', lastKnownFileType='sourcecode.swift', path=p.name, sourceTree='<group>') for p in test_sources]
asset = add('assets', 'PBXFileReference', lastKnownFileType='folder.assetcatalog', path='Assets.xcassets', sourceTree='<group>')
voice_metadata = add('voice-metadata', 'PBXFileReference', lastKnownFileType='text.json', path='VoiceCatalog.json', sourceTree='<group>')
info = add('info', 'PBXFileReference', lastKnownFileType='text.plist.xml', path='Info.plist', sourceTree='<group>')
models = add('models', 'PBXFileReference', lastKnownFileType='folder', path='Models', sourceTree='<group>')
app_group = add('app-group', 'PBXGroup', children=app_files+[asset, info, voice_metadata], path='PhononReader', sourceTree='<group>')
test_group = add('test-group', 'PBXGroup', children=test_files, path='PhononReaderUITests', sourceTree='<group>')
app_product = add('app-product','PBXFileReference', explicitFileType='wrapper.application', includeInIndex='0', path='PhononReader.app', sourceTree='BUILT_PRODUCTS_DIR')
test_product = add('test-product','PBXFileReference', explicitFileType='wrapper.cfbundle', includeInIndex='0', path='PhononReaderUITests.xctest', sourceTree='BUILT_PRODUCTS_DIR')
products = add('products', 'PBXGroup', children=[app_product,test_product], name='Products', sourceTree='<group>')
prompt = add('optimization-prompt', 'PBXFileReference', lastKnownFileType='net.daringfireball.markdown', path='tts_enhance.md', sourceTree='<group>')
main = add('main-group','PBXGroup', children=[app_group,test_group,models,prompt,products], sourceTree='<group>')
core_package=add('reader-package','XCLocalSwiftPackageReference', relativePath='.')
phonon_package=add('phonon-package','XCLocalSwiftPackageReference', relativePath='Vendor/xn-ptts/ios/PhononTTS')
core_product=add('reader-library','XCSwiftPackageProductDependency', package=core_package, productName='ReaderCore')
phonon_product=add('phonon-library','XCSwiftPackageProductDependency', package=phonon_package, productName='ptts')
app_builds=[add('source-'+p.name,'PBXBuildFile', fileRef=r) for p,r in zip(app_sources,app_files)]
test_builds=[add('test-source-'+p.name,'PBXBuildFile', fileRef=r) for p,r in zip(test_sources,test_files)]
resources=[add('resource-'+name,'PBXBuildFile',fileRef=r) for name,r in [('assets',asset),('models',models),('voices',voice_metadata),('optimization-prompt',prompt)]]
libraries=[add('link-'+name,'PBXBuildFile',productRef=r) for name,r in [('core',core_product),('phonon',phonon_product)]]
def phase(name,isa,files): return add(name,isa,buildActionMask='2147483647',files=files,runOnlyForDeploymentPostprocessing='0')
app_phases=[phase('app-sources','PBXSourcesBuildPhase',app_builds),phase('app-frameworks','PBXFrameworksBuildPhase',libraries),phase('app-resources','PBXResourcesBuildPhase',resources)]
test_phases=[phase('test-sources','PBXSourcesBuildPhase',test_builds),phase('test-frameworks','PBXFrameworksBuildPhase',[]),phase('test-resources','PBXResourcesBuildPhase',[])]
def configs(name,base):
    result=[]
    for mode in ['Debug','Release']:
        settings=dict(base)
        settings.update(SWIFT_OPTIMIZATION_LEVEL='-Onone' if mode=='Debug' else '-O', DEBUG_INFORMATION_FORMAT='dwarf' if mode=='Debug' else 'dwarf-with-dsym')
        if mode=='Debug': settings.update(SWIFT_ACTIVE_COMPILATION_CONDITIONS='$(inherited) DEBUG', ENABLE_TESTABILITY='YES')
        result.append(add(name+'-'+mode,'XCBuildConfiguration',buildSettings=settings,name=mode))
    return add(name+'-configs','XCConfigurationList',buildConfigurations=result,defaultConfigurationIsVisible='0',defaultConfigurationName='Release')
project_config=configs('project',dict(IPHONEOS_DEPLOYMENT_TARGET='18.0',SDKROOT='iphoneos',SWIFT_VERSION='6.0',CLANG_ENABLE_MODULES='YES',CLANG_ENABLE_OBJC_ARC='YES',EXCLUDED_ARCHS='x86_64',SUPPORTED_PLATFORMS='iphoneos iphonesimulator',TARGETED_DEVICE_FAMILY='1,2',SWIFT_STRICT_CONCURRENCY='complete'))
app_config=configs('app',dict(PRODUCT_NAME='$(TARGET_NAME)',PRODUCT_BUNDLE_IDENTIFIER='com.darioflores.PhononReader',INFOPLIST_FILE='PhononReader/Info.plist',CODE_SIGN_STYLE='Automatic',ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME='AccentColor',ASSETCATALOG_COMPILER_APPICON_NAME='AppIcon',LD_RUNPATH_SEARCH_PATHS=['$(inherited)','@executable_path/Frameworks'],SUPPORTS_MACCATALYST='NO',ENABLE_PREVIEWS='YES'))
test_config=configs('tests',dict(PRODUCT_NAME='$(TARGET_NAME)',PRODUCT_BUNDLE_IDENTIFIER='com.darioflores.PhononReaderUITests',GENERATE_INFOPLIST_FILE='YES',TEST_TARGET_NAME='PhononReader',CODE_SIGN_STYLE='Automatic',LD_RUNPATH_SEARCH_PATHS=['$(inherited)','@executable_path/Frameworks','@loader_path/Frameworks']))
app_target=add('app-target','PBXNativeTarget',buildConfigurationList=app_config,buildPhases=app_phases,buildRules=[],dependencies=[],name='PhononReader',packageProductDependencies=[core_product,phonon_product],productName='PhononReader',productReference=app_product,productType='com.apple.product-type.application')
proxy=add('app-proxy','PBXContainerItemProxy',containerPortal=ident('project'),proxyType='1',remoteGlobalIDString=app_target,remoteInfo='PhononReader')
dependency=add('test-dependency','PBXTargetDependency',target=app_target,targetProxy=proxy)
test_target=add('test-target','PBXNativeTarget',buildConfigurationList=test_config,buildPhases=test_phases,buildRules=[],dependencies=[dependency],name='PhononReaderUITests',productName='PhononReaderUITests',productReference=test_product,productType='com.apple.product-type.bundle.ui-testing')
project=add('project','PBXProject',attributes={'BuildIndependentTargetsInParallel':'YES','LastUpgradeCheck':'1660','TargetAttributes':{app_target:{'CreatedOnToolsVersion':'26.6'},test_target:{'CreatedOnToolsVersion':'26.6','TestTargetID':app_target}}},buildConfigurationList=project_config,compatibilityVersion='Xcode 15.0',developmentRegion='en',hasScannedForEncodings='0',knownRegions=['en','Base'],mainGroup=main,productRefGroup=products,projectDirPath='',projectRoot='',packageReferences=[core_package,phonon_package],targets=[app_target,test_target])
folder=ROOT/'PhononReader.xcodeproj'
folder.mkdir(exist_ok=True)
(folder/'project.pbxproj').write_text('// !$*UTF8*$!\n'+encode(dict(archiveVersion='1',classes={},objectVersion='60',objects=objects,rootObject=project))+'\n')
shared=folder/'xcshareddata/xcschemes'; shared.mkdir(parents=True,exist_ok=True)
def reference(key,name): return f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{key}" BuildableName="{name}" BlueprintName="{name.split(".")[0]}" ReferencedContainer="container:PhononReader.xcodeproj"/>'
app_ref=reference(app_target,'PhononReader.app'); test_ref=reference(test_target,'PhononReaderUITests.xctest')
(shared/'PhononReader.xcscheme').write_text(f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="1660" version="1.7">
<BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries>
<BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">{app_ref}</BuildActionEntry>
<BuildActionEntry buildForTesting="YES" buildForRunning="NO" buildForProfiling="NO" buildForArchiving="NO" buildForAnalyzing="NO">{test_ref}</BuildActionEntry>
</BuildActionEntries></BuildAction>
<TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES"><Testables><TestableReference skipped="NO">{test_ref}</TestableReference></Testables></TestAction>
<LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" debugServiceExtension="internal" allowLocationSimulation="YES"><BuildableProductRunnable runnableDebuggingMode="0">{app_ref}</BuildableProductRunnable></LaunchAction>
<ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" savedToolIdentifier="" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES"><BuildableProductRunnable runnableDebuggingMode="0">{app_ref}</BuildableProductRunnable></ProfileAction>
<AnalyzeAction buildConfiguration="Debug"/>
<ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>''')
print(folder)
