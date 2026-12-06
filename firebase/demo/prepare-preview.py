#!/usr/bin/env python3
"""Generate a separate simulator-only checkout without editing the regular app."""
import argparse
from pathlib import Path
import re
import shutil

parser = argparse.ArgumentParser()
parser.add_argument('destination', type=Path, help='New directory outside the repository')
parser.add_argument('--xcode-26-0', action='store_true', help='Use iOS 26.0 and Firebase 12.6 in the generated copy for Xcode 26.0.1')
args = parser.parse_args()
source = Path(__file__).resolve().parents[2]
templates = Path(__file__).resolve().parent / 'preview'
target = args.destination.expanduser().resolve()
if target == source or source in target.parents:
    parser.error('Choose a new directory outside the repository.')
if target.exists():
    parser.error('Destination already exists; choose a new directory to preserve existing work.')
target.mkdir(parents=True)
for folder in ['blend-project', 'blend-project.xcodeproj']:
    shutil.copytree(source / folder, target / folder, ignore=shutil.ignore_patterns('xcuserdata', 'GoogleService-Info.plist', 'Package.resolved'))
for filename in ['AppDelegate.swift', 'SceneDelegate.swift']:
    shutil.copyfile(templates / filename, target / 'blend-project' / filename)
project = target / 'blend-project.xcodeproj/project.pbxproj'
text = project.read_text().replace('com.iosclass.blend-project', 'com.iosclass.blend-preview')
text = text.replace('INFOPLIST_KEY_CFBundleDisplayName = Blend;', 'INFOPLIST_KEY_CFBundleDisplayName = "Blend Preview";')
if args.xcode_26_0:
    text = re.sub(r'IPHONEOS_DEPLOYMENT_TARGET = [\d.]+;', 'IPHONEOS_DEPLOYMENT_TARGET = 26.0;', text)
    text = text.replace('minimumVersion = 13.0.1;', 'minimumVersion = 12.6.0;')
project.write_text(text)
if args.xcode_26_0:
    service = target / "blend-project/Services/CoffeePreferenceService.swift"
    service.write_text(service.read_text().replace(
        "final class CoffeePreferenceService: CoffeePreferenceProviding {",
        "final class CoffeePreferenceService: CoffeePreferenceProviding {\n    // Swift 6.2 / older iOS runtime compatibility (swiftlang/swift#88036).\n    nonisolated deinit {}"))
print(f'Prepared simulator preview: {target / "blend-project.xcodeproj"}')
print('Bundle: com.iosclass.blend-preview. Local project: demo-blend-showcase. Presenter: Aarav (21 cafés).')
