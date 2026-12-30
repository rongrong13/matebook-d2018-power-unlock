# Contributing

感谢你愿意改进这个 MateBook D 2018 功耗研究项目。

## Before submitting

1. Never commit BIOS images, ACPI tables, NVRAM backups, `CpuSetup` captures, product keys, serial numbers, local absolute paths, usernames, logs, or proprietary tools.
2. Keep writes limited to the documented offsets and ranges unless a change is clearly marked experimental and has an independent safety case.
3. Explain your exact hardware, BIOS version, cooling condition, and test procedure.
4. Run `pwsh -NoProfile -File .\tests\Core.Tests.ps1` before opening a pull request.
5. Use sanitized examples only.

## Pull requests

- Prefer small, reviewable changes.
- Add or update tests for parsing, byte patching, or validation logic.
- Update README and safety documentation when behavior changes.
- By contributing, you confirm that you have the right to submit the change under the repository license.
