"""生成 ReadJournal.xcodeproj/project.pbxproj（无第三方依赖，纯本地 iOS App）。"""
import os, hashlib

BASE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(BASE, "ReadJournal")
OUT = os.path.join(BASE, "ReadJournal.xcodeproj", "project.pbxproj")
os.makedirs(os.path.dirname(OUT), exist_ok=True)

def uid(key: str) -> str:
    return hashlib.md5(("ReadJournal|" + key).encode()).hexdigest().upper()[:24]

def q(s: str) -> str:
    return '"' + s.replace('\\', '\\\\').replace('"', '\\"') + '"'

swift_files = []
for root, dirs, files in os.walk(SRC):
    dirs[:] = [d for d in dirs if d not in ("Resources", "Assets.xcassets")]
    for f in sorted(files):
        if f.endswith(".swift"):
            swift_files.append(os.path.relpath(os.path.join(root, f), SRC))

# 资源（stickers 作为 folder reference 整体拷贝，保证 Bundle.main/stickers/... 路径不变）
resource_files = [
    ("Resources/reading_offline.sqlite", "file", "Resources/reading_offline.sqlite"),
    ("Resources/asset_index.json", "text.json", "Resources/asset_index.json"),
    ("Resources/stickers", "folder", "Resources/stickers"),
    ("PrivacyInfo.xcprivacy", "text.xml", "PrivacyInfo.xcprivacy"),
    ("Assets.xcassets", "folder.assetcatalog", "Assets.xcassets"),
]

file_refs = {}
for rel in swift_files:
    file_refs[rel] = (uid("ref:" + rel), "sourcecode.swift", os.path.basename(rel), "<group>")
for rel, ftype, path in resource_files:
    file_refs[rel] = (uid("ref:" + rel), ftype, os.path.basename(rel), "<group>")

PRODUCT = uid("product:app")
PROJECT = uid("project")
TARGET = uid("target")
MAIN_GROUP = uid("group:")
PRODUCTS_GROUP = uid("group:products")
SRC_GROUP = uid("group:src")
SOURCE_PHASE = uid("phase:sources")
FRAMEWORK_PHASE = uid("phase:frameworks")
RESOURCE_PHASE = uid("phase:resources")
PROJECT_CONF_LIST = uid("conflist:project")
TARGET_CONF_LIST = uid("conflist:target")
PROJ_DEBUG = uid("conf:project:debug")
PROJ_RELEASE = uid("conf:project:release")
TGT_DEBUG = uid("conf:target:debug")
TGT_RELEASE = uid("conf:target:release")

# 分组结构
groups = {}
def ensure_group(path_key: str, display: str, parent: str):
    if path_key not in groups:
        groups[path_key] = [uid("group:" + path_key), display, parent, [], []]
    return groups[path_key][0]

ensure_group("", "ReadJournal", MAIN_GROUP)
for sub in ["App", "Data", "Logic", "UI"]:
    ensure_group(sub, sub, ensure_group("", "ReadJournal", MAIN_GROUP))

for rel in swift_files:
    folder = os.path.dirname(rel)
    gid = ensure_group(folder, os.path.basename(folder) if folder else "ReadJournal", MAIN_GROUP)
    groups[folder][3].append(file_refs[rel][0])
for rel, _, _ in resource_files:
    folder = os.path.dirname(rel)
    gid = ensure_group(folder, os.path.basename(folder) if folder else "ReadJournal", MAIN_GROUP)
    groups[folder][3].append(file_refs[rel][0])

# 顶层目录顺序：App / Data / Logic / UI / Resources / Assets.xcassets / Products
main_children = [groups[k][0] for k in ["App", "Data", "Logic", "UI", "Resources"]]
main_children.append(file_refs["PrivacyInfo.xcprivacy"][0])
main_children.append(file_refs["Assets.xcassets"][0])
main_children.append(PRODUCTS_GROUP)
groups[""][3] = main_children

lines = []
lines.append("// !$*UTF8*$!")
lines.append("{")
lines.append("\tarchiveVersion = 1;")
lines.append("\tclasses = {")
lines.append("\t};")
lines.append("\tobjectVersion = 56;")
lines.append("\tobjects = {")

# PBXBuildFile
lines.append("\t\t/* Begin PBXBuildFile section */")
for rel in swift_files:
    lines.append(f"\t\t{uid('bf:' + rel)} /* {os.path.basename(rel)} in Sources */ = {{isa = PBXBuildFile; fileRef = {file_refs[rel][0]} /* {os.path.basename(rel)} */; }};")
for rel, _, _ in resource_files:
    lines.append(f"\t\t{uid('bf:' + rel)} /* {os.path.basename(rel)} in Resources */ = {{isa = PBXBuildFile; fileRef = {file_refs[rel][0]} /* {os.path.basename(rel)} */; }};")
lines.append("\t\t/* End PBXBuildFile section */")

# PBXFileReference
lines.append("\t\t/* Begin PBXFileReference section */")
lines.append(f"\t\t{PRODUCT} /* ReadJournal.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = ReadJournal.app; sourceTree = BUILT_PRODUCTS_DIR; }};")
for rel, (fid, ftype, name, tree) in file_refs.items():
    line = f"\t\t{fid} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = {ftype}; path = {q(name)}; sourceTree = {q(tree)};"
    if rel.startswith("Resources/stickers"):
        line += " explicitFileType = folder;"
    line += " };"
    lines.append(line)
lines.append("\t\t/* End PBXFileReference section */")

# PBXFrameworksBuildPhase
lines.append("\t\t/* Begin PBXFrameworksBuildPhase section */")
lines.append(f"\t\t{FRAMEWORK_PHASE} /* Frameworks */ = {{")
lines.append("\t\t\tisa = PBXFrameworksBuildPhase;")
lines.append("\t\t\tbuildActionMask = 2147483647;")
lines.append("\t\t\tfiles = (")
lines.append("\t\t\t);")
lines.append("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
lines.append("\t\t};")
lines.append("\t\t/* End PBXFrameworksBuildPhase section */")

# PBXGroup
lines.append("\t\t/* Begin PBXGroup section */")
for key, (gid, display, parent, children, _) in groups.items():
    lines.append(f"\t\t{gid} /* {display} */ = {{")
    lines.append("\t\t\tisa = PBXGroup;")
    lines.append("\t\t\tchildren = (")
    for c in children:
        lines.append(f"\t\t\t\t{c},")
    lines.append("\t\t\t);")
    lines.append(f"\t\t\tpath = {q(display)};" if display else "\t\t\tpath = ReadJournal;")
    lines.append("\t\t\tsourceTree = \"<group>\";")
    lines.append("\t\t};")
lines.append(f"\t\t{PRODUCTS_GROUP} /* Products */ = {{")
lines.append("\t\t\tisa = PBXGroup;")
lines.append("\t\t\tchildren = (")
lines.append(f"\t\t\t\t{PRODUCT} /* ReadJournal.app */,")
lines.append("\t\t\t);")
lines.append("\t\t\tname = Products;")
lines.append("\t\t\tsourceTree = \"<group>\";")
lines.append("\t\t};")
lines.append("\t\t/* End PBXGroup section */")

# PBXNativeTarget
lines.append("\t\t/* Begin PBXNativeTarget section */")
lines.append(f"\t\t{TARGET} /* ReadJournal */ = {{")
lines.append("\t\t\tisa = PBXNativeTarget;")
lines.append(f"\t\t\tbuildConfigurationList = {TARGET_CONF_LIST} /* Build configuration list for PBXNativeTarget \"ReadJournal\" */;")
lines.append("\t\t\tbuildPhases = (")
lines.append(f"\t\t\t\t{SOURCE_PHASE} /* Sources */,")
lines.append(f"\t\t\t\t{FRAMEWORK_PHASE} /* Frameworks */,")
lines.append(f"\t\t\t\t{RESOURCE_PHASE} /* Resources */,")
lines.append("\t\t\t);")
lines.append("\t\t\tbuildRules = (")
lines.append("\t\t\t);")
lines.append("\t\t\tdependencies = (")
lines.append("\t\t\t);")
lines.append("\t\t\tname = ReadJournal;")
lines.append("\t\t\tproductName = ReadJournal;")
lines.append(f"\t\t\tproductReference = {PRODUCT} /* ReadJournal.app */;")
lines.append('\t\t\tproductType = "com.apple.product-type.application";')
lines.append("\t\t};")
lines.append("\t\t/* End PBXNativeTarget section */")

# PBXProject
lines.append("\t\t/* Begin PBXProject section */")
lines.append(f"\t\t{PROJECT} /* Project object */ = {{")
lines.append("\t\t\tisa = PBXProject;")
lines.append("\t\t\tattributes = {")
lines.append("\t\t\t\tBuildIndependentTargetsInParallel = 1;")
lines.append('\t\t\t\tLastSwiftUpdateCheck = 1600;')
lines.append("\t\t\t\tLastUpgradeCheck = 1600;")
lines.append("\t\t\t\tTargetAttributes = {")
lines.append(f"\t\t\t\t\t{TARGET} = {{")
lines.append("\t\t\t\t\t\tCreatedOnToolsVersion = 16.0;")
lines.append("\t\t\t\t\t};")
lines.append("\t\t\t\t};")
lines.append("\t\t\t};")
lines.append(f"\t\t\tbuildConfigurationList = {PROJECT_CONF_LIST} /* Build configuration list for PBXProject \"ReadJournal\" */;")
lines.append("\t\t\tcompatibilityVersion = \"Xcode 14.0\";")
lines.append("\t\t\tdevelopmentRegion = en;")
lines.append("\t\t\thasScannedForEncodings = 0;")
lines.append("\t\t\tknownRegions = (")
lines.append("\t\t\t\ten,")
lines.append("\t\t\t\tBase,")
lines.append("\t\t\t);")
lines.append(f"\t\t\tmainGroup = {MAIN_GROUP};")
lines.append(f"\t\t\tproductRefGroup = {PRODUCTS_GROUP} /* Products */;")
lines.append('\t\t\tprojectDirPath = "";')
lines.append("\t\t\tprojectRoot = \"\";")
lines.append("\t\t\ttargets = (")
lines.append(f"\t\t\t\t{TARGET} /* ReadJournal */,")
lines.append("\t\t\t);")
lines.append("\t\t};")
lines.append("\t\t/* End PBXProject section */")

# PBXResourcesBuildPhase
lines.append("\t\t/* Begin PBXResourcesBuildPhase section */")
lines.append(f"\t\t{RESOURCE_PHASE} /* Resources */ = {{")
lines.append("\t\t\tisa = PBXResourcesBuildPhase;")
lines.append("\t\t\tbuildActionMask = 2147483647;")
lines.append("\t\t\tfiles = (")
for rel, _, _ in resource_files:
    lines.append(f"\t\t\t\t{uid('bf:' + rel)} /* {os.path.basename(rel)} in Resources */,")
lines.append("\t\t\t);")
lines.append("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
lines.append("\t\t};")
lines.append("\t\t/* End PBXResourcesBuildPhase section */")

# PBXSourcesBuildPhase
lines.append("\t\t/* Begin PBXSourcesBuildPhase section */")
lines.append(f"\t\t{SOURCE_PHASE} /* Sources */ = {{")
lines.append("\t\t\tisa = PBXSourcesBuildPhase;")
lines.append("\t\t\tbuildActionMask = 2147483647;")
lines.append("\t\t\tfiles = (")
for rel in swift_files:
    lines.append(f"\t\t\t\t{uid('bf:' + rel)} /* {os.path.basename(rel)} in Sources */,")
lines.append("\t\t\t);")
lines.append("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
lines.append("\t\t};")
lines.append("\t\t/* End PBXSourcesBuildPhase section */")

# XCBuildConfiguration
lines.append("\t\t/* Begin XCBuildConfiguration section */")
common_project = [
    ("ALWAYS_SEARCH_USER_PATHS", "NO"),
    ("CLANG_ENABLE_MODULES", "YES"),
    ("CLANG_ENABLE_OBJC_ARC", "YES"),
    ("IPHONEOS_DEPLOYMENT_TARGET", "16.0"),
    ("SDKROOT", "iphoneos"),
    ("SWIFT_VERSION", "5.0"),
]
for cid, name in [(PROJ_DEBUG, "Debug"), (PROJ_RELEASE, "Release")]:
    lines.append(f"\t\t{cid} /* {name} */ = {{")
    lines.append("\t\t\tisa = XCBuildConfiguration;")
    lines.append("\t\t\tbuildSettings = {")
    for k, v in common_project:
        lines.append(f"\t\t\t\t{k} = {v};")
    if name == "Debug":
        lines.append("\t\t\t\tDEBUG_INFORMATION_FORMAT = dwarf;")
        lines.append("\t\t\t\tSWIFT_ACTIVE_COMPILATION_CONDITIONS = DEBUG;")
        lines.append("\t\t\t\tSWIFT_OPTIMIZATION_LEVEL = \"-Onone\";")
        lines.append("\t\t\t\tGCC_PREPROCESSOR_DEFINITIONS = (\"DEBUG=1\", \"$(inherited)\");")
    else:
        lines.append("\t\t\t\tDEBUG_INFORMATION_FORMAT = \"dwarf-with-dsym\";")
        lines.append("\t\t\t\tSWIFT_COMPILATION_MODE = wholemodule;")
        lines.append("\t\t\t\tSWIFT_OPTIMIZATION_LEVEL = \"-O\";")
    lines.append("\t\t\t};")
    lines.append(f"\t\t\tname = {name};")
    lines.append("\t\t};")

common_target = [
    ("ASSETCATALOG_COMPILER_APPICON_NAME", "AppIcon"),
    ("CODE_SIGN_STYLE", "Automatic"),
    ("CURRENT_PROJECT_VERSION", "1"),
    ("GENERATE_INFOPLIST_FILE", "YES"),
    ("INFOPLIST_KEY_CFBundleDisplayName", '"慢译手帐"'),
    ("INFOPLIST_KEY_ITSAppUsesNonExemptEncryption", "NO"),
    ("INFOPLIST_KEY_NSPhotoLibraryAddUsageDescription", '"用于把小手帐图片保存到你的相册。"'),
    ("INFOPLIST_KEY_UIApplicationSceneManifest_Generation", "YES"),
    ("INFOPLIST_KEY_UILaunchScreen_Generation", "YES"),
    ("INFOPLIST_KEY_UISupportedInterfaceOrientations", "UIInterfaceOrientationPortrait"),
    ("INFOPLIST_KEY_UIUserInterfaceStyle", "Light"),
    ("IPHONEOS_DEPLOYMENT_TARGET", "16.0"),
    ("MARKETING_VERSION", "1.0.0"),
    ("PRODUCT_BUNDLE_IDENTIFIER", "com.readjournal.ios"),
    ("PRODUCT_NAME", '"$(TARGET_NAME)"'),
    ("SDKROOT", "iphoneos"),
    ("SWIFT_VERSION", "5.0"),
    ("TARGETED_DEVICE_FAMILY", "1"),
]
for cid, name in [(TGT_DEBUG, "Debug"), (TGT_RELEASE, "Release")]:
    lines.append(f"\t\t{cid} /* {name} */ = {{")
    lines.append("\t\t\tisa = XCBuildConfiguration;")
    lines.append("\t\t\tbuildSettings = {")
    for k, v in common_target:
        lines.append(f"\t\t\t\t{k} = {v};")
    if name == "Debug":
        lines.append("\t\t\t\tSWIFT_ACTIVE_COMPILATION_CONDITIONS = DEBUG;")
        lines.append("\t\t\t\tSWIFT_OPTIMIZATION_LEVEL = \"-Onone\";")
    else:
        lines.append("\t\t\t\tSWIFT_COMPILATION_MODE = wholemodule;")
        lines.append("\t\t\t\tSWIFT_OPTIMIZATION_LEVEL = \"-O\";")
    lines.append("\t\t\t};")
    lines.append(f"\t\t\tname = {name};")
    lines.append("\t\t};")
lines.append("\t\t/* End XCBuildConfiguration section */")

# XCConfigurationList
lines.append("\t\t/* Begin XCConfigurationList section */")
lines.append(f"\t\t{PROJECT_CONF_LIST} /* Build configuration list for PBXProject \"ReadJournal\" */ = {{")
lines.append("\t\t\tisa = XCConfigurationList;")
lines.append("\t\t\tbuildConfigurations = (")
lines.append(f"\t\t\t\t{PROJ_DEBUG} /* Debug */,")
lines.append(f"\t\t\t\t{PROJ_RELEASE} /* Release */,")
lines.append("\t\t\t);")
lines.append("\t\t\tdefaultConfigurationIsVisible = 0;")
lines.append("\t\t\tdefaultConfigurationName = Release;")
lines.append("\t\t};")
lines.append(f"\t\t{TARGET_CONF_LIST} /* Build configuration list for PBXNativeTarget \"ReadJournal\" */ = {{")
lines.append("\t\t\tisa = XCConfigurationList;")
lines.append("\t\t\tbuildConfigurations = (")
lines.append(f"\t\t\t\t{TGT_DEBUG} /* Debug */,")
lines.append(f"\t\t\t\t{TGT_RELEASE} /* Release */,")
lines.append("\t\t\t);")
lines.append("\t\t\tdefaultConfigurationIsVisible = 0;")
lines.append("\t\t\tdefaultConfigurationName = Release;")
lines.append("\t\t};")
lines.append("\t\t/* End XCConfigurationList section */")

lines.append("\t};")
lines.append(f"\trootObject = {PROJECT} /* Project object */;")
lines.append("}")

with open(OUT, "w", encoding="utf-8") as f:
    f.write("\n".join(lines) + "\n")
print("generated", OUT, "swift files:", len(swift_files), "resources:", len(resource_files))
