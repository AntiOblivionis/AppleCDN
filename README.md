# AppleCDN 仅自用

给 Mihomo 的 Apple 内容分发规则。适合希望在中国大陆优先使用阿里云 CDN，又不想固定节点 IP 的用户。

[订阅文件](https://raw.githubusercontent.com/AntiOblivionis/AppleCDN/main/apple-cdn.txt) · [配置示例](mihomo.yaml) · [检查记录](https://github.com/AntiOblivionis/AppleCDN/actions)

## 覆盖范围

| 业务 | 原始域名 |
| --- | --- |
| Apple Music 在线音频 | `aod.itunes.apple.com` |
| iOS、Mac 应用下载 | `iosapps.itunes.apple.com`、`osxapps.itunes.apple.com` |
| 系统更新 | `updates.cdn-apple.com`、`updates-http.cdn-apple.com`、`swcdn.apple.com` |
| 商店和音乐封面 | `is1-ssl.mzstatic.com` 至 `is5-ssl.mzstatic.com` |

规则使用实际 DNS 应答里出现过的别名。Mihomo 继续解析当前节点 IP。服务商可以调整线路、停止提供别名或改变资源分配，无法保证同省、同运营商或更快。使用前后请比较实际起播和下载速度。

## 工作方式

[apple-cdn.txt](apple-cdn.txt) 同时提供两种数据。每个 `# alias` 分组的第一行是 CDN 别名，后面是使用它的苹果域名。所有非注释行都可作为精确域名由 Mihomo 原生 `domain` provider 读取。

1. **指定解析器**。将 [mihomo.yaml](mihomo.yaml) 里的两个条目合并到已有配置，放在更宽泛的 DNS 规则之前。原生 provider 每 12 小时检查更新，命中后使用阿里 DoH。只做这步不会改写 CNAME。
2. **指定服务商**。Windows 同步脚本读取本地 provider 缓存，为允许的域名生成 [hosts 映射](https://wiki.metacubex.one/config/dns/hosts/)。原生 [rule-provider](https://wiki.metacubex.one/config/rule-providers/) 不会自动修改 hosts。下面的完整安装会同时写入两部分，无需提前手动合并。

## Windows 完整安装

适用于 PowerShell 7.2 及以上、Mihomo 和本机配置文件。脚本按 UTF-8、两空格缩进的常规 YAML 块处理。目录下需要 `mihomo.exe` 和 `config.yaml`，配置中需要已有顶层 `hosts:`、`rule-providers:` 以及 `dns:` 下的 `nameserver-policy:`。启用内置 DNS 和 `use-hosts`，建议在 `redir-host` 模式使用。不会创建 TUN 或修改系统 DNS。

先下载仓库，检查脚本，从仓库根目录运行下面的命令。请按实际情况设置目录。可选的控制器热重载如有认证可通过当前进程环境变量 `MIHOMO_SECRET` 提供。避免把认证信息放入计划任务参数。

```powershell
$dir = 'C:\Mihomo'
New-Item -ItemType Directory -Force "$dir\rule_provider" | Out-Null
New-Item -ItemType Directory -Force "$dir\AppleCDN" | Out-Null
Copy-Item .\Sync-AppleCDN.ps1 "$dir\AppleCDN\Sync-AppleCDN.ps1"
Copy-Item .\apple-cdn.txt "$dir\rule_provider\apple-cdn.txt"
.\Sync-AppleCDN.ps1 -HomeDir $dir -Mode Preview
.\Sync-AppleCDN.ps1 -HomeDir $dir -Mode Install
```

**默认只写入磁盘。** 首次安装后需要重启 Mihomo 一次。后续原生 provider 独立在线更新，hosts 的变更在下一次正常启动时生效。仅在确认内核能安全热重载时才给安装、同步或卸载命令加上 `-Reload -ControllerPort 9090`。Windows TUN 环境建议使用默认模式。

日常用 Windows 任务计划程序，以运行用户的普通权限每小时执行一次下面的命令。使用经过检查的本地脚本绝对路径，保持控制器配置一致。

```powershell
pwsh.exe -NoProfile -NonInteractive -File "C:\Mihomo\AppleCDN\Sync-AppleCDN.ps1" -HomeDir "C:\Mihomo" -Mode Sync
```

脚本只读取本地缓存，不下载或执行远程脚本。订阅没有变化时不会写配置或重载。映射变化时会先检查源域名和目标域名，再运行 `mihomo -t`、备份配置并原子替换文件。可选的热重载调用失败时尝试恢复备份。备份可能包含私有配置，请妥善保管。已经建立的连接可能继续复用原节点。

仅使用可信的订阅源。Mihomo 自行下载域名列表，脚本的白名单仅约束本地别名写入。新增白名单外的业务需要人工更新脚本。请勿在三个 `BEGIN AppleCDN` 与 `END AppleCDN` 标记区内手工添加其他条目。

## 撤销

先停用相应的计划任务，再执行以下命令。删除托管配置后，缓存和备份仍保留在本机。

```powershell
.\Sync-AppleCDN.ps1 -HomeDir 'C:\Mihomo' -Mode Remove
```

## 维护

变更集中在 `apple-cdn.txt`。提交前对照正常 DNS 解析链，检查原域名和别名配对，再运行 `pwsh -File tests/Check.ps1` 与 `python tests/check_dns.py`。GitHub Actions 每日检查目标别名能否解析到公网 IPv4，失败时保留原文件供人工复核。这个检查不代表播放器、实际下载或所有地区可用。主分支合并变更后原订阅地址继续有效。

有关服务用途及社区经验，参见 [Apple 网络文档](https://support.apple.com/zh-cn/101555)、[Apple Music 和封面讨论](https://www.v2ex.com/t/875060) 及 [App Store 和系统更新讨论](https://t.me/s/ibilibili/1027)。本仓库为社区项目。
