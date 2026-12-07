"""Validate inputs before anything is rendered.

The slug ends up in image tags, a Python package name, file paths and shell commands. Treat it as untrusted input:
allow-list the format instead of trying to escape it everywhere it's used.
Values are rendered with `jsonify` (an escaped string literal): pasted raw into quotes, a value containing `"` could
inject code into this very hook.
"""
import re
import sys

checks = {
    "service_slug": ({{ cookiecutter.service_slug | jsonify }}, r"^[a-z][a-z0-9]*(-[a-z0-9]+)*$", "lowercase words joined by '-'"),
    "package_name": ({{ cookiecutter.package_name | jsonify }}, r"^[a-z][a-z0-9_]*$", "a valid Python package name"),
    "owner": ({{ cookiecutter.owner | jsonify }}, r"^@[A-Za-z0-9][A-Za-z0-9-]*(/[A-Za-z0-9._-]+)?$", "an @user or @org/team handle"),
    "pipeline_sha": ({{ cookiecutter.pipeline_sha | jsonify }}, r"^[0-9a-f]{40}$", "a full 40-character commit SHA, not a tag or branch"),
}

errors = [f"  {name}={value!r}: must be {rule}" for name, (value, pattern, rule) in checks.items()
          if not re.fullmatch(pattern, value)]
if errors:
    print("Invalid template inputs:\n" + "\n".join(errors), file=sys.stderr)
    sys.exit(1)
