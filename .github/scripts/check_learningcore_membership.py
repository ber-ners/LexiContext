#!/usr/bin/env python3
"""Verify that every Swift source under Maccy/LearningCore is a real member of the Xcode app target.

Checks normalized relative paths against PBXFileReference entries, their PBXBuildFile
entries, and membership in a PBXSourcesBuildPhase. Also fails on stale LearningCore
file references whose source file no longer exists on disk.
"""

import pathlib
import re
import sys

pbx = pathlib.Path("Maccy.xcodeproj/project.pbxproj").read_text(encoding="utf-8")
errors = []

entries = {}
for m in re.finditer(r'([A-Z0-9]{24})\s*/\*.*?\*/\s*=\s*\{(.*?)\};', pbx, re.S):
    entries[m.group(1)] = m.group(2)

refs = {}
for ident, body in entries.items():
    if not re.search(r'\bisa\s*=\s*PBXFileReference\b', body):
        continue
    path = re.search(r'\bpath\s*=\s*"([^"]+)"', body)
    if path:
        refs[ident] = path.group(1).replace("\\", "/")

build_files = {}
for ident, body in entries.items():
    if not re.search(r'\bisa\s*=\s*PBXBuildFile\b', body):
        continue
    file_ref = re.search(r'\bfileRef\s*=\s*([A-Z0-9]{24})', body)
    if file_ref:
        build_files[ident] = file_ref.group(1)

in_sources = set()
for phase in re.finditer(r'\bisa\s*=\s*PBXSourcesBuildPhase\s*;(.*?)\n\s*\};', pbx, re.S):
    files = re.search(r'\bfiles\s*=\s*\((.*?)\);', phase.group(1), re.S)
    if files:
        in_sources.update(re.findall(r'\b[A-Z0-9]{24}\b', files.group(1)))

ref_ids_by_path = {}
for ident, path in refs.items():
    ref_ids_by_path.setdefault(path, set()).add(ident)

root = pathlib.Path("Maccy/LearningCore")
swift_files = sorted(root.rglob("*.swift"))
if not swift_files:
    print("::error::Maccy/LearningCore 下没有找到任何 Swift 文件")
    sys.exit(1)

for file in swift_files:
    rel = file.as_posix().removeprefix("Maccy/")
    ids = ref_ids_by_path.get(rel, set())
    if not ids:
        errors.append(f"Missing PBXFileReference for {rel}")
        continue
    if not any(ref in ids and build in in_sources for build, ref in build_files.items()):
        errors.append(f"Not in any PBXSourcesBuildPhase: {rel}")

for ident, path in refs.items():
    if (path.startswith("LearningCore/") and path.endswith(".swift")
            and not pathlib.Path("Maccy", path).is_file()):
        errors.append(f"Stale PBXFileReference {ident}: {path} (file missing on disk)")

if errors:
    print("LearningCore membership FAILED:")
    for error in errors:
        print(f"  - {error}")
    sys.exit(1)
print(f"LearningCore membership OK: {len(swift_files)} Swift files verified")
