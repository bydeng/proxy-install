# proxy-install

面向 **OpenWrt / ImmortalWrt 25.x、Debian、Ubuntu**（`x86_64` / `aarch64`）的透明代理一键安装器，管理两个互斥的代理内核：

- **sing-box reF1nd**：TUN 透明代理（默认，28 个策略组 + Yacd/LuCI）
- **honk**：eBPF 透明代理（实验性，doona 面板）

项目只分发脚本、公开 UI 与图标，**不包含任何真实订阅 URL、token、API 密钥、节点凭据或缓存**。

## 核心功能

- sing-box **reF1nd fork**（必须是 reF1nd，官方版不支持配置里的 `providers`），默认版本 `1.14.6-reF1nd`
- TUN 自动重定向透明代理，完整的分流规则、DNS/FakeIP、28 个策略组与国内/海外/游戏平台分流
- 多网卡 / 多网段透明代理，不写死 LAN 接口、IP 或网段
- OpenWrt 使用 procd + LuCI 管理页；Debian/Ubuntu 使用 systemd + Yacd
- Yacd 策略组图标注入，支持更新上游 Yacd 后自动恢复图标
- 支持添加/删除订阅、更新配置模板、手动更新本地规则集（不创建定时任务）
- 支持 GitHub 加速代理，下载失败自动回退镜像，sing-box 二进制校验固定 SHA256
- 可选安装 **honk**（eBPF），支持 sing-box ↔ honk 一键切换
- 每日配置备份（保留 30 天）、安装前快照、失败自动回滚、幂等重复运行
- `full` / `honk` 安装后提供 `pi` 快捷命令，输入 `pi` 直接打开交互菜单

## 支持范围

| 项目 | 支持 |
|---|---|
| 系统 | OpenWrt / ImmortalWrt 25.x、Debian、Ubuntu（systemd） |
| 架构 | `uname -m` = `x86_64` 或 `aarch64` |
| sing-box | reF1nd fork；默认 `1.14.6-reF1nd`（`amd64-musl` / `arm64-musl`） |
| 管理界面 | OpenWrt：LuCI（服务 → sing-box）；Debian/Ubuntu：Yacd（通常 `http://<IP>:9095/ui/`） |
| honk | 实验性；OpenWrt/ImmortalWrt 25.12+（apk 源）或 Debian/Ubuntu（systemd，内核 ≥ 6.12） |
| honk 界面 | doona 面板 `http://<LAN IP>:9527/ui/`；OpenWrt 额外安装 `luci-app-honk`（服务 → daehonk） |
| 运行方式 | 在目标设备本地以 root 执行 |

## 快速开始

```sh
wget -O /tmp/proxy-install.sh \
  https://raw.githubusercontent.com/bydeng/proxy-install/main/install.sh
sh /tmp/proxy-install.sh
```

`raw.githubusercontent.com` 不可用时改用镜像：

```sh
wget -O /tmp/proxy-install.sh \
  'https://gh-proxy.com/https://raw.githubusercontent.com/bydeng/proxy-install/main/install.sh'
sh /tmp/proxy-install.sh
```

单独下载 raw 脚本时若旁边没有 `assets/`，脚本会自动下载仓库源码包（约 13 MB）。

## 交互菜单

运行 `sh install.sh` 进入交互菜单。菜单支持 `0` / `q` 返回或退出，空回车会提示重新输入。

**主菜单**

| 选项 | 作用 |
|---:|---|
| `1` | sing-box 管理菜单 |
| `2` | honk 管理菜单 |
| `3` | 切换代理内核（sing-box ↔ honk） |
| `0` / `q` | 退出 |

**sing-box 管理菜单**

| 选项 | 作用 |
|---:|---|
| `1` | 全量安装 / 更新（二进制、配置、服务、LuCI、Yacd 图标、备份、sysctl） |
| `2` | 仅恢复 Yacd 图标 |
| `3` | 更新 Yacd 到上游最新构建并恢复图标 |
| `4` | 手动更新规则集 |
| `5` | 添加 / 选择 GitHub 加速代理 |
| `6` | 添加订阅 |
| `7` | 删除订阅 |
| `8` | 更新配置模板（保留订阅、密钥和自定义规则） |
| `9` | 切换为 sing-box（停止并禁用 honk） |
| `0` / `q` | 返回主菜单 |

**honk 管理菜单**

| 选项 | 作用 |
|---:|---|
| `1` | 安装 / 更新 honk |
| `2` | 切换为 honk（停止并禁用 sing-box） |
| `3` | 查看状态与面板地址 |
| `0` / `q` | 返回主菜单 |

### 快捷命令 `pi`

`full` / `honk` 安装完成后会安装：

| 系统 | `pi` 路径 |
|---|---|
| OpenWrt / ImmortalWrt | `/usr/bin/pi` |
| Debian / Ubuntu | `/usr/local/bin/pi` |

之后在目标机终端直接输入 `pi` 即可打开交互菜单，也支持透传参数（如 `pi --help`）。`pi` 调用 `/usr/libexec/proxy-install/install.sh`，选择需要资源的操作时会按需下载最新源码包。

## 非交互模式

```sh
sh install.sh full            # sing-box 全量安装/更新
sh install.sh yacd            # 仅注入/恢复 Yacd 图标
sh install.sh yacd-update     # 更新 Yacd 并恢复图标
sh install.sh rules           # 手动更新规则集
sh install.sh proxy           # 选择 GitHub 加速代理（需要交互终端）
sh install.sh sub-add         # 添加订阅
sh install.sh sub-del         # 删除订阅
sh install.sh template-update # 更新配置模板
sh install.sh honk            # 安装/更新并激活 honk
sh install.sh switch-honk     # 切换为 honk
sh install.sh switch-singbox  # 切换为 sing-box
```

别名：`update-yacd`、`update-rules`、`add-sub`、`del-sub`、`update-template`、`use-honk`、`use-singbox`。也可用 `--mode <模式>` 或环境变量 `PROXY_INSTALL_MODE`。

常用环境变量：

| 环境变量 | 说明 |
|---|---|
| `PROXY_INSTALL_MODE` | 非交互模式（适合 `wget \| sh`） |
| `PROXY_INSTALL_CONFIG` | 等同 `--config`，导入私有配置包（目录或 tar.gz） |
| `PROXY_INSTALL_API_SECRET` | 全新配置的 API secret（任意非空值） |
| `PROXY_INSTALL_SUBSCRIPTION_URL` | Debian/Ubuntu 全新安装或 honk 首次安装的订阅地址 |
| `PROXY_INSTALL_HONK_INTRANET_SUBSCRIPTION_URL` | honk 可选“内网”订阅（设为空字符串表示不写入） |
| `PROXY_INSTALL_SUB_TAG` | 添加/删除订阅时指定 provider 标签 |
| `PROXY_INSTALL_HONK_LAN_IFACE` | honk LAN 接口（`none` 表示仅本机出站） |
| `PROXY_INSTALL_HONK_REPLACE_CONFIG=1` | honk 已有配置时备份后用标准模板重建 |
| `PROXY_INSTALL_GITHUB_PROXY` | 临时覆盖 GitHub 加速代理（空字符串=禁用） |
| `PROXY_INSTALL_MIRROR` | 覆盖 GitHub 镜像前缀（空字符串=禁用镜像回退） |
| `SINGBOX_VERSION` / `SINGBOX_SHA256` | 覆盖 reF1nd 版本及其压缩包 SHA256 |
| `OP_YACD_REPO` / `OP_YACD_REF` | 覆盖 Yacd 上游（默认 `MetaCubeX/Yacd`、`gh-pages`） |

旧名 `SINGBOX_INSTALL_*` 与 `OP_SINGBOX_*` 环境变量仍作为兼容别名接受。

## 使用说明

### 代理内核互斥

sing-box（TUN）与 honk（eBPF）都会接管系统转发、DNS 和路由/内核钩子，**不能同时启用或运行**；同时运行会导致流量重复代理或回环、断网和端口冲突。脚本始终只保留一个引擎处于启用/运行状态，被停用引擎的配置原样保留，可随时切回：

- 安装或切换到 honk 前会停止并禁用 sing-box（以及 `dae`）。
- 安装或切换到 sing-box 前会停止并禁用 honk。
- 切换失败会自动恢复切换前状态；切换时会重启 dnsmasq 清除 FakeIP 缓存。
- honk 模板的 doona 面板固定监听 `0.0.0.0:9527`，避免与 sing-box 的 9090/9095 端口冲突。

### sing-box 配置

全量安装时：

1. **已有 `/etc/singbox/config.json`**：直接复用现有配置与缓存，只升级二进制、服务、图标等。
2. **用 `--config` 导入私有配置包**：`sh install.sh full --config /root/proxy-install-private.tar.gz`（也可以是目录）。
3. **全新安装**：从模板生成初始配置，`providers` 为空。安装时会提示输入 API secret（写入 `services[].secret` 与 `experimental.clash_api.secret`）。
   - OpenWrt 全新安装后**不自动启动**：打开 LuCI → 服务 → sing-box → 添加订阅，再手动启动。
   - Debian/Ubuntu 全新安装会继续提示输入订阅 URL，并自动启用启动服务。

### 订阅管理

- `sub-add`：输入标签（如 `sub`、`sub2`）和订阅 URL；下载预检节点列表后写入 provider，并把标签加入现有 providers 策略组。运行中会热加载并验证进程稳定，失败自动回滚。
- `sub-del`：选择已有 provider 删除，同时清理策略组引用和缓存文件；至少保留一个 provider。
- 非交互：`PROXY_INSTALL_SUB_TAG=<tag>`、`PROXY_INSTALL_SUBSCRIPTION_URL=<url>`。

### 配置模板与规则集

- `sh install.sh template-update`：把新模板的策略组、路由规则、DNS 规则和规则集同步到现有配置，保留 `providers`、密钥和自定义规则；无差异时不修改、不重载。
- `sh install.sh rules`：手动下载、校验（`sing-box check`）并原子替换本地规则缓存；**不创建定时任务**，失败时保留原规则和配置。

### Yacd 面板

- `sh install.sh yacd`：只恢复 28 个策略组图标，不动二进制、配置和进程。
- `sh install.sh yacd-update`：从上游 `MetaCubeX/Yacd` 更新前端，自动重新注入图标并保留 `metacubexd` 目录；可随时重新执行恢复图标。

### GitHub 加速代理

入口为 sing-box 菜单第 5 项或 `sh install.sh proxy`。内置 `https://github.ddyb.cc/`、`https://ghp.ddyb.cc/`，可添加自定义前缀或清除选择；选择保存在 `/etc/proxy-install/github-proxy`。下载失败会回退默认策略/镜像，但不跳过 SHA256 与配置校验。

### honk（实验性）

- 安装：`sh install.sh honk` 或 honk 菜单第 1 项；OpenWrt/ImmortalWrt 25.12+ 或 Debian/Ubuntu（内核 ≥ 6.12）。
- 首次安装会提示输入主订阅 URL（可选“内网”订阅），生成 `/etc/honk/config.dae`（权限 0600），并清除 doona 管理员状态（首次打开面板需重新创建管理员）。
- doona 面板：`http://<LAN IP>:9527/ui/`；OpenWrt 可在 LuCI → 服务 → daehonk 管理。
- 重复安装保留现有 `config.dae`；设置 `PROXY_INSTALL_HONK_REPLACE_CONFIG=1` 才会按标准模板重建。
- Steam 下载 CDN 默认直连并使用国内 DNS 解析，商店/社区等仍走代理。

### Debian / Ubuntu

- 使用 systemd 服务 `/etc/systemd/system/sing-box.service`，不安装 LuCI，管理界面使用 Yacd。
- 要求 root、systemd 运行中、`apt-get` 可用；不支持无 systemd 的容器直接执行 `full`。
- 常用命令：

```sh
sudo systemctl status sing-box
sudo systemctl reload sing-box
sudo journalctl -u sing-box -f
```

### 多网段

模板不写死 LAN 接口或网段，TUN 使用 `auto_route` + `auto_redirect` 且不限制入口接口，多个 LAN 网段自动生效；运行中新增或修改网卡 IP 后重启一次 sing-box 即可。

## 默认路径

| 路径 | 说明 |
|---|---|
| `/usr/local/bin/sing-box` | sing-box reF1nd 二进制 |
| `/etc/singbox/` | 配置、订阅缓存、规则缓存、Yacd/dashboard |
| `/etc/init.d/sing-box` 或 `/etc/systemd/system/sing-box.service` | 服务脚本 |
| `/usr/libexec/proxy-install-update-rules` | 手动规则更新器 |
| `/usr/bin/pi` 或 `/usr/local/bin/pi` | `pi` 快捷命令 |
| `/usr/libexec/proxy-install/install.sh` | `pi` 调用的安装器副本 |
| `/root/proxy-install-backups/` | 安装前备份（带 `manifest`） |
| `/root/singbox_backup/daily/` | 每日配置备份（保留 30 天） |
| `/etc/honk/config.dae` | honk 配置 |

## 备份与卸载

每次安装会在 `/root/proxy-install-backups/<时间戳>-<PID>/` 创建快照，`manifest` 每行格式为 `状态|原路径|备份文件名`。如需恢复，先停止服务再按 `manifest` 拷回。

卸载先停止服务并禁止自启：

```sh
/etc/init.d/sing-box stop
/etc/init.d/sing-box disable
```

然后删除 `/etc/singbox`、二进制、服务脚本、LuCI 文件（OpenWrt）、`/usr/libexec/proxy-install-update-rules`、`/usr/libexec/proxy-install`、`pi` 命令及备份任务对应的 cron 行；Debian/Ubuntu 另需删除 `/etc/cron.d/proxy-install-backup`、`/etc/systemd/system/sing-box.service` 等 systemd 文件并执行 `systemctl daemon-reload`。详情可查看安装前的备份目录。

## 安全注意事项

- 不要提交 `/etc/singbox/config.json`、订阅 URL、API secret、`/etc/honk/config.dae`、`honk.db` 或完整备份目录到公开仓库。
- 订阅 URL 在终端输入或命令参数中可能可见，请只在可信环境操作。
- 建议仅在可信局域网使用管理端口（9090/9095/9527），对外暴露前自行配置防火墙和强 secret。
