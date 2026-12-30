<div align="center">

# ⚡ MateBook D 2018 · Power Unlock

**A carefully bounded PL1 + IMON research toolkit for HUAWEI MateBook D 2018 (MRC-WX0 / i5-8250U / MX150)**

[![Device](https://img.shields.io/badge/device-MateBook%20D%202018-0052D9?style=for-the-badge)](#-兼容性)
[![Platform](https://img.shields.io/badge/platform-Windows%2010%20%7C%2011-0078D4?style=for-the-badge)](https://www.microsoft.com/windows/)
[![PowerShell](https://img.shields.io/badge/PowerShell-5.1%20%7C%207-5391FE?style=for-the-badge&logo=powershell)](https://github.com/PowerShell/PowerShell)
[![License](https://img.shields.io/badge/license-MITNC--1.1-orange?style=for-the-badge)](LICENSE)

[简体中文](#-简体中文) · [English](#-english) · [Safety Guide](docs/POWER-PLAYBOOK.md) · [Security](SECURITY.md) · [Research Notice](NOTICE.md)

</div>

> [!CAUTION]
> **BIOS NVRAM 写入具有风险，散热能力决定了实际收益。** 只调整功耗墙而不改善散热，可能让 CPU 更快撞温度墙，甚至导致持续高温、降频抖动、关机或硬件损伤。不要盲目照抄高倍率；先清灰、检查硅脂和散热条件，再逐步测试。

> [!IMPORTANT]
> 本项目**只针对 HUAWEI MateBook D 2018（MRC-WX0，i5-8250U + MX150，InsydeH2O BIOS 1.37）**完成过研究与实机验证。其他机型、BIOS 或 CPU 的 NVRAM 偏移不同，严禁套用。

## 🚀 简体中文

### 这个项目做什么

MateBook D 2018 的 15 W 持续功耗受到平台多层限制。本项目记录了在该机型上验证过的 BIOS NVRAM 调整路径，并提供一个带安全边界的 PowerShell 工具：

- 读取 `CpuSetup` 变量；
- 只修改 PL1（偏移 `0x10`，4 字节小端，单位 mW）；
- 只修改 IMON Slope（偏移 `0x148–0x14B`，4 组百分比字节）；
- 写入前保存本机基线，写入后回读并检查除目标字节外的其他数据没有变化；
- 支持预设、自定义 15–40 W、只读状态和恢复基线；
- 不上传、不内置任何实机固件、NVRAM 或 BIOS 数据。

> [!NOTE]
> H2OUVE、其驱动和厂商 NVRAM 数据**不包含在本仓库**。使用者需要自行合法取得工具，并自行承担工具来源、签名和兼容性风险。

### 兼容性

| 项目 | 已验证值 |
| --- | --- |
| 机型 | HUAWEI MateBook D 2018 / MRC-WX0 |
| CPU / GPU | Intel Core i5-8250U / NVIDIA MX150 |
| BIOS | InsydeH2O 1.37 |
| 目标变量 | `CpuSetup`，长度 `0x204` |
| PL1 偏移 | `0x10` |
| IMON 偏移 | `0x148–0x14B` |
| 工具 | 外部 `H2OUVE-W-CONSOLEx64.exe` |

### 预设与边界

| 倍率 | PL1 | IMON 字节 | IMON | 估算有效功耗 |
| --- | ---: | ---: | ---: | ---: |
| 1.0× | 15000 mW | `0x00` | AUTO / 100% | 15.0 W |
| 1.33× | 20160 mW | `0x4B` | 75% | 20.0 W |
| 1.5× | 22500 mW | `0x43` | 67% | 22.39 W |
| 1.67× | 25000 mW | `0x3C` | 60% | 25.0 W |
| 2.0× | 30000 mW | `0x32` | 50% | 30.0 W |
| 2.33× | 35000 mW | `0x2B` | 43% | 34.88 W |
| 2.67× | 40000 mW | `0x26` | 38% | 39.47 W |

自定义模式限制在 **15–40 W**。软件边界不等于散热安全边界：即使工具允许 40 W，也不代表你的机器、硅脂、环境温度或电池状态能长期承受。

### 安全建议

1. 先清理风扇和散热器，确认进出风口通畅，必要时更换硅脂。
2. 使用可靠电源适配器，记录环境温度和 CPU/GPU 负载。
3. 第一次只做 `status` 和 `DryRun`，不要直接写入。
4. 首次写入建议从 `1.33` 或 `1.5` 开始，不要一开始就追求 30 W+。
5. 每次写入后重启，并用 HWiNFO、墙插功率计或稳定负载确认温度、频率和功耗。
6. 长时间满载、渲染或多小时游戏中，优先保守档位；出现持续高温、异常降频、关机或电池异常时立即回滚。
7. XTU 与 ThrottleStop 不要同时运行，避免争抢电压或功耗相关 MSR。

完整操作检查表见 [docs/POWER-PLAYBOOK.md](docs/POWER-PLAYBOOK.md)。

### 工具用法

要求 Windows PowerShell 5.1 或 PowerShell 7、管理员权限，以及本机已有的 H2OUVE 工具目录。默认目录为 `C:\t\h2ouve`，也可以通过 `-ToolDir` 或环境变量 `MATEBOOK_H2OUVE_DIR` 指定。

```powershell
# 只读当前状态
pwsh -File .\tools\MateBookPower.ps1 -Action status

# 预览 1.5× 写入计划，不修改 NVRAM
pwsh -File .\tools\MateBookPower.ps1 -Action apply -Preset 1.5 -DryRun

# 备份当前 CpuSetup 与全部 NVRAM 变量到本地
pwsh -File .\tools\MateBookPower.ps1 -Action backup

# 写入 1.5×；执行前会再次确认
pwsh -File .\tools\MateBookPower.ps1 -Action apply -Preset 1.5

# 写入自定义 20 W
pwsh -File .\tools\MateBookPower.ps1 -Action apply -Preset custom -Watts 20

# 恢复首次运行本工具时保存的基线
pwsh -File .\tools\MateBookPower.ps1 -Action restore
```

写入 NVRAM 后通常需要完整重启才会在 POST 阶段生效。工具默认会拒绝非 `MRC-WX0` 机型；只有在你完全理解风险时才使用 `-ForceUnsupportedModel`。

### 本机数据放在哪里

- 首次写入前会保存 `power_baseline_original.txt`：这是恢复基线，不进入 Git 仓库；
- `backups/all_backup_*.txt` 保存完整的本机 NVRAM 快照，只应留在本地；
- 临时读取和校验文件在工具目录中创建并在用完后删除；
- 这些文件可能包含设备唯一信息、产品密钥或其他敏感内容，**不要上传到 GitHub、网盘、Issue 或聊天群**。

### 工作原理

```mermaid
flowchart LR
    A[H2OUVE -gv CpuSetup] --> B[解析 0x204 字节数据]
    B --> C[仅替换 0x10 与 0x148–0x14B]
    C --> D[H2OUVE -sv 写入 NVRAM]
    D --> E[再次 -gv 回读]
    E --> F{目标字节正确且其他字节未变?}
    F -->|是| G[重启后验证]
    F -->|否| H[报错并要求恢复基线]
```

IMON Slope 会影响 CPU 自己的功耗计量，因此监控软件显示的瓦数可能偏低。判断是否真正生效，应同时观察频率、温度、稳定性和墙插功率，不要只看软件瓦数。

### 隐私与发布边界

公开仓库刻意不包含：

- 本机 BIOS 原始镜像、ACPI 表、NVRAM 全量备份或 `CpuSetup` 原始转储；
- Windows 产品密钥、设备序列号、UUID 或其他唯一标识；
- 个人姓名、邮箱、Windows 用户名、任务计划用户 ID 或本机绝对路径；
- H2OUVE、驱动、下载缓存、运行日志和当前机器配置快照。

公开示例只描述偏移、公式、预设和检查逻辑，不携带可识别到具体机器的数据。

### 学习研究用途与免责声明

本项目仅供个人学习、硬件与软件研究、互操作性研究、教学讨论，以及对本人所有或已获明确授权的兼容设备进行可逆测试。**中国法下不存在普遍适用的“下载后 24 小时内删除即可免责”规则**；本项目不依赖这种说法，也不授权传播第三方专有软件、固件、驱动、密钥或设备唯一标识。

完整的使用条件、散热安全边界与责任限制见 [NOTICE.md](NOTICE.md)。

### 测试

解析与字节变更逻辑可在没有 H2OUVE、也不触碰硬件的环境中测试：

```powershell
pwsh -NoProfile -File .\tests\Core.Tests.ps1
```

这些测试只验证内存中的 `CpuSetup` 文本解析、目标偏移修改和长度校验，不代表已经对你的机器执行写入。

### 许可证与免责声明

本项目采用 **MIT + No Capture License 1.1（MITNC-1.1）**，详见 [LICENSE](LICENSE)。MITNC-1.1 是 source-available 许可证，不是 OSI 认证的开源许可证。

本项目按“现状”提供，不附带任何担保。BIOS/NVRAM 写入、散热条件、第三方工具、系统策略和使用方式均由使用者自行判断并承担责任。

---

## 🇬🇧 English

### Overview

This repository documents and automates a narrowly scoped PL1 + IMON adjustment path for the **HUAWEI MateBook D 2018 (MRC-WX0, i5-8250U + MX150, InsydeH2O BIOS 1.37)**.

The PowerShell tool wraps an externally supplied H2OUVE executable, changes only:

- PL1 at offset `0x10` (4-byte little-endian milliwatts);
- IMON Slope at offsets `0x148–0x14B`;

and then reads the variable back to verify both the target fields and the untouched remainder.

> [!CAUTION]
> Higher power limits only make sense when the cooling system is healthy. Clean the fan and heatsink first, test conservatively, and never apply these offsets to another laptop model or BIOS.

### Quick start

```powershell
pwsh -File .\tools\MateBookPower.ps1 -Action status
pwsh -File .\tools\MateBookPower.ps1 -Action apply -Preset 1.5 -DryRun
pwsh -File .\tools\MateBookPower.ps1 -Action apply -Preset 1.5
pwsh -File .\tests\Core.Tests.ps1
```

### Privacy and distribution

No BIOS image, ACPI table, NVRAM dump, `CpuSetup` capture, serial number, product key, local path, H2OUVE binary, or driver is distributed. Runtime backups stay local and may contain sensitive machine data.

### Research-use notice

This project is intended only for personal study, hardware and software research, interoperability study, education, and reversible testing on devices you own or are expressly authorized to maintain. There is no generally applicable “delete within 24 hours” exemption in PRC law, and this project does not rely on one. See [NOTICE.md](NOTICE.md) for the full notice, safety boundaries, and responsibility limitations.

### License

Licensed under **MIT + No Capture License 1.1 (MITNC-1.1)**. See [LICENSE](LICENSE). It is source-available, not an OSI-approved open-source license.

<div align="center">

**🧊 先散热 · 先备份 · 先预览 · 再写入**

Built for research, preservation, and careful upgrades of aging hardware.

</div>
