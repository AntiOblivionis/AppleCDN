# AppleCDN 仅自用

[mihomo.yaml](mihomo.yaml) 是手工维护的 Mihomo `hosts` 配置片段，用来为部分 Apple 下载和图片域名指定阿里云 CDN 别名。具体节点 IP 仍由 DNS 动态解析。

## 用法

将文件里 `hosts:` 下的条目按需合并到现有配置的同名区块，保留其他映射。同一个域名只写一次。使用 Mihomo 内置 DNS 时需启用 `use-hosts`。应用配置后，已有连接可能继续使用旧节点。

| 业务 | 域名 |
| --- | --- |
| Apple Music 在线音频 | `aod.itunes.apple.com` |
| iOS、Mac 应用下载 | `iosapps.itunes.apple.com`、`osxapps.itunes.apple.com` |
| 系统更新 | `updates.cdn-apple.com`、`updates-http.cdn-apple.com`、`swcdn.apple.com` |
| 音乐封面和商店图片 | `is1-ssl.mzstatic.com` 至 `is5-ssl.mzstatic.com` |

## 维护

只需编辑 [mihomo.yaml](mihomo.yaml)。仓库变更后，使用者手动合并需要的条目。没有自动同步。

别名来自实测 DNS 应答。五个图片域名共享同一个别名。CDN 调度会随网络和时间变化，更新前应核对原域名的解析链及实际使用效果。某个业务异常时，移除相应映射即可恢复默认调度。

参考 [Mihomo hosts 配置](https://wiki.metacubex.one/config/dns/hosts/)、[Apple 网络文档](https://support.apple.com/zh-cn/101555)、[Apple Music 与封面讨论](https://www.v2ex.com/t/875060) 和 [App Store 与系统更新讨论](https://t.me/s/ibilibili/1027)。
