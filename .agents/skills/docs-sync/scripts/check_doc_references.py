#!/usr/bin/env python3
"""Ищет в документации ссылки на код, которого больше нет.

Сканирует AGENTS.md, CLAUDE.md, README.md и docs/astral-genesis/**/*.md (кроме .obsidian/) на
обратные кавычки вида `C_Foo`, `S_Foo.bar()`, `RS_Foo`, а также на пути файлов
(`src/entities/body/e_body.tscn`), локальные ссылки Markdown и имена проверок. Идентификатор без единого совпадения в
src/ или addons/ (кроме addons/gecs — апстрим-сабмодуль), либо путь, которого
нет на диске, — вероятно, устарел после переименования/удаления.

Не автофикс: регулярка ловит и случайные совпадения (например, обычные слова
в обратных кавычках) — список нужно проверить глазами, а не применять слепо.

По умолчанию пропускает docs/astral-genesis/Задачи/ (роадмап намеренно
описывает ещё не реализованный код) — добавить --include-roadmap, чтобы
включить и его.

Места, где в обратных кавычках стоят не наши имена (гипотетические C_Idle,
C_State, компоненты внешнего example_card_game), помечаются в вики
комментарием в конце самой строки:

    `q.changed([C_X])` — пример <!-- docs-sync: skip-line -->

Строка с таким комментарием пропускается при сверке идентификаторов и путей
(не ссылок [[wikilinks]]); остальные строки абзаца проверяются как обычно.
Для длинного куска без своего кода есть блочная пара на отдельных строках:

    <!-- docs-sync: skip -->
    ...
    <!-- /docs-sync: skip -->

Обсидиан такие комментарии не показывает. Незакрытый блок скрипт ругает в
stderr.

Использование:
    python check_doc_references.py [--include-roadmap]
"""
from __future__ import annotations

import re
import sys
from pathlib import Path
from urllib.parse import unquote

CHECK_NAME_RE = re.compile(r"(?:dev/)?([a-z][a-z0-9_]*_check)")
LOCAL_LINK_RE = re.compile(r"\]\((?![a-zA-Z][\w+.-]*:|/)([^)#\s]+)(?:#[^)]*)?\)")
IDENT_RE = re.compile(r"\b(?:C|S|E|O|A|RS)_[A-Za-z0-9_]+\b")
BACKTICK_RE = re.compile(r"`([^`\n]+)`")
SKIP_START_RE = re.compile(r"<!--\s*docs-sync:\s*skip\s*-->")
SKIP_END_RE = re.compile(r"<!--\s*/docs-sync:\s*skip\s*-->")
SKIP_LINE_RE = re.compile(r"<!--\s*docs-sync:\s*skip-line\s*-->")
PATH_LIKE_RE = re.compile(
    r"^[\w./\\-]+\.(?:gd|tscn|tres|glb|svg|png|jpg|jpeg|md|json|cfg)$"
)
EXCLUDED_CODE_PARTS = {"gecs"}  # апстрим-сабмодуль, не наш код


def find_repo_root(start: Path) -> Path:
    for candidate in (start, *start.parents):
        if (candidate / "project.godot").exists():
            return candidate
    raise SystemExit("Не найден project.godot — запускать внутри репозитория")


def collect_doc_files(repo_root: Path, include_roadmap: bool) -> list[Path]:
    docs = [repo_root / name for name in ("AGENTS.md", "CLAUDE.md", "README.md")]
    vault = repo_root / "docs" / "astral-genesis"
    roadmap = vault / "Задачи"
    for path in sorted(vault.rglob("*.md")):
        if ".obsidian" in path.parts:
            continue
        if not include_roadmap and roadmap in path.parents:
            continue
        docs.append(path)
    return [d for d in docs if d.exists()]


def collect_code_text(repo_root: Path) -> str:
    blobs: list[str] = []
    for base in (repo_root / "src", repo_root / "addons"):
        if not base.exists():
            continue
        for path in base.rglob("*.gd"):
            if EXCLUDED_CODE_PARTS & set(path.parts):
                continue
            try:
                blobs.append(path.read_text(encoding="utf-8", errors="ignore"))
            except OSError:
                continue
    return "\n".join(blobs)


def skipped_lines(text: str, rel: str) -> set[int]:
    """Номера строк между маркерами docs-sync: skip (сами маркеры — тоже) и строк с skip-line."""
    skipped: set[int] = set()
    open_at = 0
    for lineno, line in enumerate(text.splitlines(), 1):
        if SKIP_LINE_RE.search(line):
            skipped.add(lineno)
        if SKIP_START_RE.search(line):
            open_at = open_at or lineno
        if open_at:
            skipped.add(lineno)
        if SKIP_END_RE.search(line):
            open_at = 0
    if open_at:
        print(f"Незакрытый маркер docs-sync: skip — {rel}:{open_at}", file=sys.stderr)
    return skipped


def check_identifiers(
    doc_files: list[Path], code_blob: str, repo_root: Path
) -> dict[str, list[tuple[int, str]]]:
    stale: dict[str, list[tuple[int, str]]] = {}
    for doc in doc_files:
        text = doc.read_text(encoding="utf-8", errors="ignore")
        rel = str(doc.relative_to(repo_root))
        skipped = skipped_lines(text, rel)
        for lineno, line in enumerate(text.splitlines(), 1):
            if lineno in skipped:
                continue
            for match in BACKTICK_RE.finditer(line):
                token = match.group(1)
                for ident in dict.fromkeys(IDENT_RE.findall(token)):
                    base = ident.split(".")[0]
                    pattern = re.compile(r"\b" + re.escape(base) + r"\b")
                    if not pattern.search(code_blob):
                        stale.setdefault(rel, []).append((lineno, ident))
    return stale


def check_paths(
    doc_files: list[Path], repo_root: Path
) -> dict[str, list[tuple[int, str]]]:
    missing: dict[str, list[tuple[int, str]]] = {}
    for doc in doc_files:
        text = doc.read_text(encoding="utf-8", errors="ignore")
        rel = str(doc.relative_to(repo_root))
        skipped = skipped_lines(text, rel)
        for lineno, line in enumerate(text.splitlines(), 1):
            if lineno in skipped:
                continue
            for link in LOCAL_LINK_RE.finditer(BACKTICK_RE.sub("", line)):
                path = unquote(link.group(1))
                if not (doc.parent / path).exists():
                    missing.setdefault(rel, []).append((lineno, path))
            for match in BACKTICK_RE.finditer(line):
                token = match.group(1).strip().removeprefix("res://")
                check = CHECK_NAME_RE.fullmatch(token)
                if check:
                    if not (repo_root / "dev" / f"{check[1]}.tscn").is_file():
                        missing.setdefault(rel, []).append((lineno, token))
                    continue
                if "/" not in token and "\\" not in token:
                    continue
                if not PATH_LIKE_RE.match(token):
                    continue
                from_root = (repo_root / token).resolve()
                from_doc = (doc.parent / token).resolve()
                if not from_root.exists() and not from_doc.exists():
                    missing.setdefault(rel, []).append((lineno, token))
    return missing


def check_wikilinks(repo_root: Path) -> dict[str, list[tuple[int, str]]]:
    """Битые [[wikilinks]] внутри вики.

    Obsidian не роняет ошибку на ссылке в никуда — она просто красится другим
    цветом, поэтому переименование файла тихо рвёт ссылки на него. Роадмап здесь
    НЕ пропускаем: карточки ссылаются друг на друга, и битая ссылка между ними —
    настоящая опечатка, а не «код ещё не написан».
    """
    vault = repo_root / "docs" / "astral-genesis"
    if not vault.exists():
        return {}
    notes = {
        p.stem for p in vault.rglob("*.md") if ".obsidian" not in p.parts
    }
    # Вложения (![[эскиз.png]]) ищутся по имени файла с расширением.
    attachments = {
        p.name
        for p in vault.rglob("*")
        if p.is_file() and p.suffix != ".md" and ".obsidian" not in p.parts
    }
    broken: dict[str, list[tuple[int, str]]] = {}
    for path in sorted(vault.rglob("*.md")):
        if ".obsidian" in path.parts:
            continue
        rel = str(path.relative_to(repo_root))
        text = path.read_text(encoding="utf-8", errors="ignore")
        for lineno, line in enumerate(text.splitlines(), 1):
            # Перенос строки внутри [[...]] Obsidian не понимает, поэтому
            # ссылку ищем построчно — «незакрытая» ссылка так и всплывёт.
            # Код в обратных кавычках — не ссылка: `[[x, y, z, side], …]` это массив.
            for match in re.finditer(r"\[\[([^\]|#\n]+)", BACKTICK_RE.sub("", line)):
                name = match.group(1).strip()
                if name and name not in notes and name not in attachments:
                    broken.setdefault(rel, []).append((lineno, name))
    return broken


def main() -> int:
    include_roadmap = "--include-roadmap" in sys.argv
    repo_root = find_repo_root(Path(__file__).resolve())
    doc_files = collect_doc_files(repo_root, include_roadmap)
    code_blob = collect_code_text(repo_root)

    stale_idents = check_identifiers(doc_files, code_blob, repo_root)
    missing_paths = check_paths(doc_files, repo_root)
    broken_links = check_wikilinks(repo_root)

    if not stale_idents and not missing_paths and not broken_links:
        print("Ссылки в документации не расходятся с кодом.")
        return 0

    if stale_idents:
        print(
            "Возможно устаревшие идентификаторы "
            "(не найдены в src/, addons/ кроме gecs):"
        )
        for doc, items in stale_idents.items():
            for lineno, ident in items:
                print(f"  {doc}:{lineno}  `{ident}`")

    if missing_paths:
        print("\nПути, которых нет на диске:")
        for doc, items in missing_paths.items():
            for lineno, token in items:
                print(f"  {doc}:{lineno}  `{token}`")

    if broken_links:
        print("\nБитые [[wikilinks]] (нет такой заметки в вики):")
        for doc, items in broken_links.items():
            for lineno, name in items:
                print(f"  {doc}:{lineno}  [[{name}]]")

    return 1


if __name__ == "__main__":
    raise SystemExit(main())
