#!/usr/bin/env python3
"""スキルの frontmatter、skills/README.md の一覧、Markdown の相対リンクを検査する。"""

import re
import subprocess
import sys
from pathlib import Path
from urllib.parse import unquote

import yaml

ROOT = Path(__file__).resolve().parent.parent
SKILLS_DIR = ROOT / "skills"
NAME_PATTERN = re.compile(r"^[a-z0-9]+(-[a-z0-9]+)*$")
FENCE_PATTERN = re.compile(r"^ {0,3}(`{3,}|~{3,})")
LINK_PATTERN = re.compile(r"!?\[[^\]]*\]\(\s*<?([^)\s>]+)>?(?:\s+\"[^\"]*\")?\s*\)")
INLINE_CODE_PATTERN = re.compile(r"(`+).+?\1")


def read_frontmatter(path):
    text = path.read_text(encoding="utf-8")
    match = re.match(r"^---\n(.*?)\n---\n", text, re.DOTALL)
    if not match:
        raise ValueError("frontmatter が無い")
    data = yaml.safe_load(match.group(1))
    if not isinstance(data, dict):
        raise ValueError("frontmatter がマッピングではない")
    return data


def check_skill(skill_dir):
    skill_md = skill_dir / "SKILL.md"
    if not skill_md.is_file():
        return [f"{skill_dir.relative_to(ROOT)}: SKILL.md が無い"]

    where = skill_md.relative_to(ROOT)
    try:
        data = read_frontmatter(skill_md)
    except (ValueError, yaml.YAMLError) as e:
        return [f"{where}: {e}"]

    errors = []
    name = data.get("name")
    if name != skill_dir.name:
        errors.append(f"{where}: name '{name}' がディレクトリ名 '{skill_dir.name}' と違う")
    elif len(name) > 64 or not NAME_PATTERN.match(name):
        errors.append(f"{where}: name '{name}' は64文字以内の小文字英数字とハイフンにする")

    description = data.get("description")
    if not isinstance(description, str) or not description.strip():
        errors.append(f"{where}: description が無い")
    elif len(description) > 1024:
        errors.append(f"{where}: description が1024文字を超える（{len(description)}文字）")
    return errors


def iter_links(path):
    in_fence = None
    for lineno, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        fence = FENCE_PATTERN.match(line)
        if fence:
            marker = fence.group(1)
            if in_fence is None:
                in_fence = marker
            elif marker[0] == in_fence[0] and len(marker) >= len(in_fence):
                in_fence = None
            continue
        if in_fence:
            continue
        for match in LINK_PATTERN.finditer(INLINE_CODE_PATTERN.sub("", line)):
            yield lineno, match.group(1)


def check_links(path):
    errors = []
    for lineno, target in iter_links(path):
        if re.match(r"^[a-z][a-z0-9+.-]*:", target) or target.startswith("#"):
            continue
        # 表のひな形の `[#番号](url)` のような、パスではないプレースホルダを除く。
        if "/" not in target and "." not in target:
            continue
        file_part = unquote(target.split("#", 1)[0])
        resolved = (path.parent / file_part).resolve()
        if not resolved.exists():
            errors.append(f"{path.relative_to(ROOT)}:{lineno}: リンク先 '{target}' が無い")
    return errors


def check_skills_index(skill_dirs):
    readme = SKILLS_DIR / "README.md"
    listed = {
        target.split("/", 1)[0]
        for _, target in iter_links(readme)
        if target.endswith("/SKILL.md")
    }
    actual = {d.name for d in skill_dirs}
    errors = [f"skills/README.md: {name} が一覧に無い" for name in sorted(actual - listed)]
    errors += [f"skills/README.md: {name} は skills/ に無い" for name in sorted(listed - actual)]
    return errors


def tracked_markdown_files():
    output = subprocess.run(
        ["git", "ls-files", "-z", "*.md"],
        cwd=ROOT, check=True, capture_output=True, text=True,
    ).stdout
    return [ROOT / p for p in output.split("\0") if p]


def main():
    skill_dirs = sorted(p for p in SKILLS_DIR.iterdir() if p.is_dir())
    errors = []
    for skill_dir in skill_dirs:
        errors += check_skill(skill_dir)
    errors += check_skills_index(skill_dirs)
    for path in tracked_markdown_files():
        errors += check_links(path)

    for error in errors:
        print(error, file=sys.stderr)
    if errors:
        print(f"{len(errors)} 件の問題がある", file=sys.stderr)
        return 1
    print(f"{len(skill_dirs)} 個のスキルと Markdown のリンクに問題は無い")
    return 0


if __name__ == "__main__":
    sys.exit(main())
