# Security Policy

## Supported versions

Only the current `main` branch is maintained.

## Reporting a vulnerability

Please use GitHub's private vulnerability reporting for this repository. Do not open a public issue containing:

- firmware, BIOS, ACPI, or NVRAM dumps;
- product keys, serial numbers, machine GUIDs, or UUIDs;
- credentials, tokens, personal identifiers, or local absolute paths;
- third-party proprietary binaries.

Include the affected commit, Windows and BIOS versions, reproduction conditions, and a minimal sanitized description.

## Hardware safety

Any issue that can modify unintended NVRAM bytes, bypass the allowed power range, or leave a machine unable to restore its baseline should be reported privately as a safety-critical issue.
