#!/usr/bin/env python3
"""Генерирует WidgetCalc.xcodeproj: два приложения, у каждого свой виджет.

Shared/ входит во все цели — ядро калькулятора, конвертера и общий стиль.
Чтобы позже объединить: одно приложение + WidgetBundle с CalcWidget() и CurrencyWidget().
Запуск из папки проекта: python3 Tools/gen-project.py
"""
import itertools, os

TEAM = "24H9DWRHLY"  # Eleese Limited
_ids = (f"AB{n:022X}" for n in itertools.count(1))
def nid(): return next(_ids)

APPS = [
    # имя приложения, папка, отображаемое имя, bundle id, категория, виджет: имя, папка, имя
    ("GramCalc", "CalcApp", "GramCalc", "com.grammon.calc", "public.app-category.utilities",
     "GramCalcWidget", "CalcWidget", "GramCalc"),
    ("GramCurrency", "CurrencyApp", "GramCurrency", "com.grammon.currency", "public.app-category.finance",
     "GramCurrencyWidget", "CurrencyWidget", "GramCurrency"),
]

objs = []
def add(s): objs.append(s)

proj, main_grp, prod_grp, shared_grp = nid(), nid(), nid(), nid()
groups = [shared_grp]
add(f'{shared_grp} = {{isa = PBXFileSystemSynchronizedRootGroup; path = Shared; sourceTree = "<group>"; }};')
targets, products = [], []

def config_list(settings_debug, settings_release):
    d, r, l = nid(), nid(), nid()
    for i, name, s in ((d, "Debug", settings_debug), (r, "Release", settings_release)):
        body = "\n".join(f"\t\t\t\t{k} = {v};" for k, v in sorted(s.items()))
        add(f'{i} = {{\n\t\t\tisa = XCBuildConfiguration;\n\t\t\tbuildSettings = {{\n{body}\n\t\t\t}};\n\t\t\tname = {name};\n\t\t}};')
    add(f'{l} = {{isa = XCConfigurationList; buildConfigurations = ({d}, {r}, ); defaultConfigurationIsVisible = 0; defaultConfigurationName = Release; }};')
    return l

def phases():
    ids = {k: nid() for k in ("src", "fw", "res")}
    add(f'{ids["src"]} = {{isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0; }};')
    add(f'{ids["fw"]} = {{isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0; }};')
    add(f'{ids["res"]} = {{isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0; }};')
    return ids

common = {
    "CODE_SIGN_STYLE": "Automatic", "DEVELOPMENT_TEAM": TEAM, "CURRENT_PROJECT_VERSION": "4",
    "MARKETING_VERSION": "1.0", "SWIFT_VERSION": "5.0", "ENABLE_HARDENED_RUNTIME": "YES",
    "GENERATE_INFOPLIST_FILE": "YES",
    "INFOPLIST_KEY_ITSAppUsesNonExemptEncryption": "NO",
    "INFOPLIST_KEY_NSHumanReadableCopyright": '"© 2026 Eleese Limited"',
    "MACOSX_DEPLOYMENT_TARGET": "14.0",
}

for app, app_dir, app_display, bid, category, ext, ext_dir, ext_display in APPS:
    # --- виджет
    ext_grp, ext_prod, ext_tgt = nid(), nid(), nid()
    add(f'{ext_grp} = {{isa = PBXFileSystemSynchronizedRootGroup; path = {ext_dir}; sourceTree = "<group>"; }};')
    add(f'{ext_prod} = {{isa = PBXFileReference; explicitFileType = "wrapper.app-extension"; includeInIndex = 0; path = {ext}.appex; sourceTree = BUILT_PRODUCTS_DIR; }};')
    s = dict(common, PRODUCT_NAME=ext, PRODUCT_BUNDLE_IDENTIFIER=f"{bid}.widget",
             CODE_SIGN_ENTITLEMENTS=f"Config/{ext_dir}.entitlements", INFOPLIST_FILE='"Config/Widget-Info.plist"',
             INFOPLIST_KEY_CFBundleDisplayName=f'"{ext_display}"', SKIP_INSTALL="YES",
             LD_RUNPATH_SEARCH_PATHS='("$(inherited)", "@executable_path/../Frameworks", "@executable_path/../../../../Frameworks", )')
    ph = phases()
    add(f'{ext_tgt} = {{\n\t\t\tisa = PBXNativeTarget;\n\t\t\tbuildConfigurationList = {config_list(s, s)};\n'
        f'\t\t\tbuildPhases = ({ph["src"]}, {ph["fw"]}, {ph["res"]}, );\n\t\t\tbuildRules = ();\n\t\t\tdependencies = ();\n'
        f'\t\t\tfileSystemSynchronizedGroups = ({ext_grp}, {shared_grp}, );\n\t\t\tname = {ext};\n\t\t\tproductName = {ext};\n'
        f'\t\t\tproductReference = {ext_prod};\n\t\t\tproductType = "com.apple.product-type.app-extension";\n\t\t}};')

    # --- приложение
    app_grp, app_prod, app_tgt = nid(), nid(), nid()
    bf, embed, proxy, dep = nid(), nid(), nid(), nid()
    add(f'{app_grp} = {{isa = PBXFileSystemSynchronizedRootGroup; path = {app_dir}; sourceTree = "<group>"; }};')
    add(f'{app_prod} = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = {app}.app; sourceTree = BUILT_PRODUCTS_DIR; }};')
    add(f'{bf} = {{isa = PBXBuildFile; fileRef = {ext_prod}; settings = {{ATTRIBUTES = (RemoveHeadersOnCopy, ); }}; }};')
    add(f'{embed} = {{isa = PBXCopyFilesBuildPhase; buildActionMask = 2147483647; dstPath = ""; dstSubfolderSpec = 13; files = ({bf}, ); name = "Embed Foundation Extensions"; runOnlyForDeploymentPostprocessing = 0; }};')
    add(f'{proxy} = {{isa = PBXContainerItemProxy; containerPortal = {proj}; proxyType = 1; remoteGlobalIDString = {ext_tgt}; remoteInfo = {ext}; }};')
    add(f'{dep} = {{isa = PBXTargetDependency; target = {ext_tgt}; targetProxy = {proxy}; }};')
    s = dict(common, PRODUCT_NAME=app, PRODUCT_BUNDLE_IDENTIFIER=bid,
             CODE_SIGN_ENTITLEMENTS=f"Config/{app_dir}.entitlements",
             INFOPLIST_KEY_CFBundleDisplayName=f'"{app_display}"',
             INFOPLIST_KEY_LSApplicationCategoryType=f'"{category}"',
             ASSETCATALOG_COMPILER_APPICON_NAME="AppIcon",
             LD_RUNPATH_SEARCH_PATHS='("$(inherited)", "@executable_path/../Frameworks", )')
    ph = phases()
    add(f'{app_tgt} = {{\n\t\t\tisa = PBXNativeTarget;\n\t\t\tbuildConfigurationList = {config_list(s, s)};\n'
        f'\t\t\tbuildPhases = ({ph["src"]}, {ph["fw"]}, {ph["res"]}, {embed}, );\n\t\t\tbuildRules = ();\n\t\t\tdependencies = ({dep}, );\n'
        f'\t\t\tfileSystemSynchronizedGroups = ({app_grp}, {shared_grp}, );\n\t\t\tname = {app};\n\t\t\tproductName = {app};\n'
        f'\t\t\tproductReference = {app_prod};\n\t\t\tproductType = "com.apple.product-type.application";\n\t\t}};')

    groups[:0] = [app_grp, ext_grp]
    targets += [app_tgt, ext_tgt]
    products += [app_prod, ext_prod]

add(f'{main_grp} = {{isa = PBXGroup; children = ({", ".join(groups + [prod_grp])}, ); sourceTree = "<group>"; }};')
add(f'{prod_grp} = {{isa = PBXGroup; children = ({", ".join(products)}, ); name = Products; sourceTree = "<group>"; }};')

base = {"ALWAYS_SEARCH_USER_PATHS": "NO", "MACOSX_DEPLOYMENT_TARGET": "14.0", "SDKROOT": "macosx"}
dbg = dict(base, DEBUG_INFORMATION_FORMAT="dwarf", ENABLE_TESTABILITY="YES", GCC_OPTIMIZATION_LEVEL="0",
           ONLY_ACTIVE_ARCH="YES", SWIFT_ACTIVE_COMPILATION_CONDITIONS="DEBUG", SWIFT_OPTIMIZATION_LEVEL='"-Onone"')
rel = dict(base, DEBUG_INFORMATION_FORMAT='"dwarf-with-dsym"', SWIFT_COMPILATION_MODE="wholemodule",
           SWIFT_OPTIMIZATION_LEVEL='"-O"')
plist = config_list(dbg, rel)
add(f'{proj} = {{\n\t\t\tisa = PBXProject;\n\t\t\tattributes = {{ BuildIndependentTargetsInParallel = 1; LastSwiftUpdateCheck = 2700; LastUpgradeCheck = 2700; }};\n'
    f'\t\t\tbuildConfigurationList = {plist};\n\t\t\tdevelopmentRegion = ru;\n\t\t\thasScannedForEncodings = 0;\n'
    f'\t\t\tknownRegions = (ru, en, Base, );\n\t\t\tmainGroup = {main_grp};\n\t\t\tminimizedProjectReferenceProxies = 1;\n'
    f'\t\t\tpreferredProjectObjectVersion = 77;\n\t\t\tproductRefGroup = {prod_grp};\n\t\t\tprojectDirPath = "";\n\t\t\tprojectRoot = "";\n'
    f'\t\t\ttargets = ({", ".join(targets)}, );\n\t\t}};')

out = "// !$*UTF8*$!\n{\n\tarchiveVersion = 1;\n\tclasses = {\n\t};\n\tobjectVersion = 77;\n\tobjects = {\n"
out += "\n".join("\t\t" + o for o in objs)
out += f"\n\t}};\n\trootObject = {proj};\n}}\n"
here = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "WidgetCalc.xcodeproj", "project.pbxproj")
with open(here, "w") as f:
    f.write(out)
print("project.pbxproj записан")
