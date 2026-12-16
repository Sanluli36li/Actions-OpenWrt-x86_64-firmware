这个库用于自动编译[自用AiO服务器](https://36li.icu/%e5%9f%ba%e4%ba%8ed1581%e7%9a%84%e5%9e%83%e5%9c%be%e4%bd%acallinone%e6%9c%8d%e5%8a%a1%e5%99%a8/)的 x86_64 [OpenWrt](https://github.com/openwrt/openwrt) 固件。

- 源码：官方 `openwrt-25.12` 稳定分支（内核 6.12，apk 包管理器）
- 镜像：`x86/64` generic，rootfs 1G，ext4 / squashfs 均带 `.img.gz`
- 构建：GitHub Actions `ubuntu-24.04`

**注意:**  
根目录大小调整为 1G，请注意分配空间。升级时请直接上传 `.img.gz` 文件。

### 触发方式

- **手动**：Actions → Build OpenWrt x86_64 → Run workflow
- **每日检测**：每天 00:00（北京时间）比对 `openwrt-25.12` 最新提交，与上次成功构建的提交一致则跳过，有更新才编译

### 固件内容

Package | 说明 | 来源
-|-|-
`luci` + `luci-theme-argon` | LuCI 与 Argon 主题（v3 已内置设置页，无需 argon-config） | 官方 feed / [Github](https://github.com/jerrykuku/luci-theme-argon)
`luci-app-openclash` | OpenClash 插件（含 bash、ruby、ruby-yaml、kmod-tun、kmod-inet-diag、kmod-nft-tproxy、dnsmasq-full(nftset) 等依赖） | [Github](https://github.com/vernesong/OpenClash)
OpenClash Smart 内核 | 构建时下载 [vernesong/OpenClash](https://github.com/vernesong/OpenClash) 的 `core/master/smart/clash-linux-amd64.tar.gz`（`Mihomo Meta alpha-smart-...`，带 LGBM 智能分流），解压为 `/etc/openclash/core/clash_meta`，无需首次启动联网下载；workflow 中 `OPENCLASH_CORE` 控制类型（`smart` / `meta`） | [Github](https://github.com/vernesong/OpenClash/tree/master/core)
`chrony` + `luci-app-chrony` | NTP 客户端；通过 `files/etc/uci-defaults/99-chrony` 关闭 busybox sysntpd 并启用 chronyd | 官方 feed
`kmod-bnx2x` | BCM57810S 驱动 | 官方 feed
`ethtool-full` | 查看协商速率等链路信息 | 官方 feed
`openssh-server` / `openssh-keygen` / `openssh-client` / `openssh-client-utils` / `openssh-sftp-server` / `openssh-sftp-client` / `openssh-moduli` | 完整 OpenSSH 套件（替代 dropbear，dropbear 不再编入）；`files/etc/uci-defaults/99-sshd` 启用并启动 sshd，`files/etc/ssh/sshd_config.d/10-openwrt.conf` 允许 root 密码/公钥登录 | 官方 feed
`luci-app-nlbwmon` | 按设备流量统计（nlbwmon） | 官方 feed
`luci-app-vnstat2` | 按接口的流量/带宽历史统计（vnstat2） | 官方 feed
网易 UU 加速器主机加速模块 | 官方 OpenWrt x86_64 插件（无 LuCI 页面，手机 UU 主机加速 App 扫码绑定）。构建时由 `diy-part3.sh` 从网易官方 API 下载并校验 md5，预置到 `/usr/sbin/uu/`（`uuplugin_monitor.sh`、`uu.tar.gz`、`S99uuplugin`，随系统启动并自动更新）；依赖 `kmod-tun`、`curl`、`ca-bundle`，均已内置 | 网易官方 `router.uu.163.com` API

OpenClash 插件本身不包含内核，本仓库在构建时把 OpenClash 官方 Smart 内核直接写入固件（见上表，当前版本 `Mihomo Meta alpha-smart-gdaf3ad0`，与现有路由器上的内核一致）。固件内默认为新装配置（`auto_update '0'`、`core_version '0'`），不会在首次启动时联网下载或覆盖内置内核；如果导入使用 `core_type 'Smart'` 的旧配置，启动时 `clash_meta -v | grep smart` 能匹配，也不会触发内核重新下载。Smart 内核的 LGBM 模型 `/etc/openclash/Model.bin` 和 Geo 数据库没有放进固件，首次启用 Smart 分流时由 OpenClash 自动下载（或用备份里的文件手动放入）。升级内核改 `OPENCLASH_CORE` 后重新构建即可。

### 网易 UU 加速器主机加速

`diy-part3.sh` 在构建时通过网易官方接口（`/api/plugin?type=openwrt-x86_64` 与 `/api/script/monitor?type=openwrt`）拉取 x86_64 的 UU 插件包和监控脚本，校验 md5 后放入固件的 `/usr/sbin/uu/`，并写入 `/etc/rc.d/S99uuplugin` 开机启动。插件二进制是静态链接的 x86-64 ELF（`uuplugin` + 内置 `xtables-nft-multi`），不需要额外依赖包；开机后 monitor 会在 `/tmp/uu` 运行 `uuplugin`，联网时自动检查更新。使用方式：手机打开“UU 主机加速”App，在同一局域网内扫码绑定即可，无 LuCI 界面。仓库不保存闭源二进制，每次构建动态拉取最新版（本次构建为 v14.14.4，md5 `0eb1d3078b6553e8917139e8afe4f4af`）。

### 2.5G 补丁

主线 6.12 的 bnx2x 驱动在 Warpcore/BCM8727 路径上不支持 2.5G，官方原版固件无法与 MA5671A 完成 2.5G 协商，因此仍需补丁：

`patches/993-bnx2x_warpcore_8727_2_5g_sgmii_txfault.patch`

这是 [LEDE](https://github.com/coolsnowwolf/lede/blob/master/target/linux/x86/patches-6.12/993-bnx2x_warpcore_8727_2_5g_sgmii_txfault.patch) 的 6.12 版本，仓库内保存固定副本，由 `diy-part2.sh` 安装到 `target/linux/x86/patches-6.12/`。已验证可干净应用到 OpenWrt 25.12 使用的 Linux 6.12.121。

### 刷机后验证

```sh
dmesg | grep -i bnx2x        # 应出现 NIC Link is Up, 2500 Mbps full duplex
ethtool eth3                 # Speed: 2500Mb/s
chronyc tracking             # 确认 chronyd 已工作
logread | grep chronyd
/etc/init.d/sshd status      # OpenSSH 运行中；dropbear 已不在固件中
```

注意：使用 OpenSSH 后，公钥放在 `/root/.ssh/authorized_keys`；LuCI 自带的“SSH 密钥”页面只管理 dropbear 的 `/etc/dropbear/authorized_keys`，不再适用。首次开机会由 `sshd` init 脚本自动生成 `/etc/ssh/ssh_host_*_key`。