# proxy-install

面向 **OpenWrt / ImmortalWrt 24.10 / 25.x、Debian、Ubuntu**（`x86_64` / `aarch64`）的透明代理一键安装器，管理三个互斥的代理内核：

- **sing-box reF1nd**：TUN 透明代理（默认，28 个策略组 + Yacd/LuCI）
- **honk**：eBPF 透明代理（实验性，doona 面板）
- **mihomo（Clash.Meta）**：TUN 透明代理（Clash API 面板三选一：MetaCubeXD / Yacd / Zashboard）

项目只分发脚本、公开 UI 与图标，**不包含任何真实订阅 URL、token、API 密钥、节点凭据或缓存**。

## 核心功能

- sing-box **reF1nd fork**（必须是 reF1nd，官方版不支持配置里的 `providers`），默认版本 `1.14.6-reF1nd`
- TUN 自动重定向透明代理，完整的分流规则、DNS/FakeIP、28 个策略组与国内/海外/游戏平台分流
- 多网卡 / 多网段透明代理，不写死 LAN 接口、IP 或网段
- OpenWrt 使用 procd + LuCI 管理页；Debian/Ubuntu 使用 systemd + Yacd
- Yacd 策略组图标注入，支持更新上游 Yacd 后自动恢复图标
- 支持添加/删除订阅、更新配置模板、手动更新本地规则集（不创建定时任务）
- 支持 GitHub 加速代理，下载失败自动回退镜像，sing-box 二进制校验固定 SHA256
- 可选安装 **honk**（eBPF）与 **mihomo**（Clash.Meta TUN），支持 sing-box / honk / mihomo 一键切换
- mihomo 安装时输入 API 密码、选择 Clash 面板（MetaCubeXD / Yacd / Zashboard），配置模板不含任何订阅地址与节点
- mihomo 支持更新配置模板（保留订阅、API 密码与自定义策略组/规则）和手动更新本地规则集缓存（流程与 sing-box 一致，不创建定时任务）
- 每日配置备份（保留 30 天）、安装前快照、失败自动回滚、幂等重复运行
- sing-box / honk / mihomo 均支持重启、停止、查看状态；mihomo 支持在线切换面板（MetaCubeXD / Yacd / Zashboard）
- 支持一键更新脚本本身（下载最新 `install.sh`，校验后更新 `/usr/libexec/proxy-install/install.sh` 与 `pi` 快捷命令）
- `full` / `honk` / `mihomo` 安装后提供 `pi` 快捷命令，输入 `pi` 直接打开交互菜单

## 支持范围

| 项目 | 支持 |
|---|---|
| 系统 | OpenWrt / ImmortalWrt 24.10（opkg）、25.x（apk）、Debian、Ubuntu（systemd） |
| 架构 | `uname -m` = `x86_64` 或 `aarch64` |
| sing-box | reF1nd fork；默认 `1.14.6-reF1nd`（`amd64-musl` / `arm64-musl`） |
| 管理界面 | OpenWrt：LuCI（服务 → sing-box / mihomo）；Debian/Ubuntu：Yacd（通常 `http://<IP>:9095/ui/`） |
| honk | 实验性；OpenWrt/ImmortalWrt 25.12+（apk 源）或 Debian/Ubuntu（systemd，内核 ≥ 6.12）；OpenWrt 24.10 / 内核 6.6 不支持（脚本会拒绝安装） |
| honk 界面 | doona 面板 `http://<LAN IP>:9527/ui/`；OpenWrt 额外安装 `luci-app-honk`（服务 → daehonk） |
| mihomo | 默认 `1.19.36`（`MetaCubeX/mihomo` 官方 `linux-amd64-compatible` / `linux-arm64` 静态二进制） |
| mihomo 界面 | Clash API 面板 `http://<LAN IP>:9096/ui/`（安装时选择 MetaCubeXD / Yacd / Zashboard，使用安装时输入的 API 密码） |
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
| `3` | mihomo 管理菜单 |
| `4` | 切换代理内核（sing-box / honk / mihomo） |
| `5` | 更新脚本（下载最新 `install.sh` 并刷新已安装脚本与 `pi`） |
| `6` | GitHub 加速代理（添加 / 选择 / 清除） |
| `0` / `q` | 退出 |

**sing-box 管理菜单**

| 选项 | 作用 |
|---:|---|
| `1` | 全量安装 / 更新（二进制、配置、服务、LuCI、Yacd 图标、备份、sysctl） |
| `2` | 仅恢复 Yacd 图标 |
| `3` | 更新 Yacd 到上游最新构建并恢复图标 |
| `4` | 手动更新规则集 |
| `5` | 更新配置模板（保留订阅、密钥和自定义规则） |
| `6` | 添加订阅 |
| `7` | 删除订阅 |
| `8` | 重启 sing-box |
| `9` | 停止 sing-box |
| `10` | 查看状态与面板地址 |
| `11` | 切换为 sing-box（停止并禁用其他内核） |
| `0` / `q` | 返回主菜单 |

**honk 管理菜单**

| 选项 | 作用 |
|---:|---|
| `1` | 安装 / 更新 honk |
| `2` | 重启 honk |
| `3` | 停止 honk |
| `4` | 查看状态与面板地址 |
| `5` | 切换为 honk（停止并禁用其他内核） |
| `0` / `q` | 返回主菜单 |

**mihomo 管理菜单**

| 选项 | 作用 |
|---:|---|
| `1` | 安装 / 更新 mihomo（订阅 · API 密码 · 面板 · 服务） |
| `2` | 手动更新规则集（下载校验后原子替换本地规则缓存，不设定时任务） |
| `3` | 更新配置模板（保留订阅、API 密码和自定义策略组/规则） |
| `4` | 添加订阅（新增 `proxy-provider`，策略组自动包含新节点） |
| `5` | 删除订阅（移除 `proxy-provider`，至少保留一个） |
| `6` | 切换面板（MetaCubeXD / Yacd / Zashboard） |
| `7` | 重启 mihomo |
| `8` | 停止 mihomo |
| `9` | 查看状态与面板地址 |
| `10` | 切换为 mihomo（停止并禁用其他内核） |
| `0` / `q` | 返回主菜单 |

### 快捷命令 `pi`

`full` / `honk` / `mihomo` 安装完成后会安装：

| 系统 | `pi` 路径 |
|---|---|
| OpenWrt / ImmortalWrt | `/usr/bin/pi` |
| Debian / Ubuntu | `/usr/local/bin/pi` |

之后在目标机终端直接输入 `pi` 即可打开交互菜单，也支持透传参数（如 `pi --help`）。`pi` 调用 `/usr/libexec/proxy-install/install.sh`，选择需要资源的操作时会按需下载最新源码包。

常用快捷命令：

| 命令 | 作用 |
|---|---|
| `pi update` | 更新脚本（等价 `update-script`） |
| `pi -c` | 按当前运行/启用的内核更新配置模板（`update-config`） |
| `pi -s` | 按当前运行/启用的内核更新订阅 URL（`update-subscription`） |

### 更新脚本

从旧版本升级：如果已安装脚本早于 `update-script` 或 `pi` 快捷参数，旧的 `pi` 无法识别 `pi update`，需先手动下载最新 `install.sh` 并执行一次 `sh /tmp/proxy-install.sh update-script` 更新已安装副本和 `pi` 包装器；直接运行 `sh /tmp/proxy-install.sh` 只会启动下载的临时脚本，不会更新已安装副本。

`sh install.sh update-script`（别名 `self-update`，或主菜单 `5` / `pi update`）会从仓库下载最新 `install.sh`，经来源与 `sh -n` 语法校验后，备份并原子替换 `/usr/libexec/proxy-install/install.sh`，同时刷新 `pi` 快捷命令；已是最新版本时不重复写入。新脚本在下次运行 `pi` 或重新执行脚本时生效，支持已选 GitHub 加速代理与镜像回退。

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
sh install.sh mihomo          # 安装/更新并激活 mihomo
sh install.sh mihomo-rules    # 手动更新 mihomo 规则集缓存
sh install.sh mihomo-template-update # 用新模板更新 mihomo 策略组/规则
sh install.sh mihomo-sub-add  # 添加 mihomo 订阅 provider
sh install.sh mihomo-sub-del  # 删除 mihomo 订阅 provider
sh install.sh switch-honk     # 切换为 honk
sh install.sh switch-singbox  # 切换为 sing-box
sh install.sh switch-mihomo   # 切换为 mihomo
sh install.sh update-script   # 下载最新 install.sh，更新已安装脚本与 pi
sh install.sh update-config   # 按当前内核更新配置模板（pi -c）
sh install.sh update-subscription # 按当前内核更新订阅 URL（pi -s）
sh install.sh restart-singbox # 重启 sing-box（restart-honk / restart-mihomo 同理）
sh install.sh stop-singbox    # 停止 sing-box（stop-honk / stop-mihomo 同理）
sh install.sh status-singbox  # 查看状态与面板地址（status-honk / status-mihomo 同理）
sh install.sh mihomo-ui       # 切换 mihomo 面板（metacubexd / yacd / zashboard）
```

别名：`update-yacd`、`update-rules`、`add-sub`、`del-sub`、`update-template`、`use-honk`、`use-singbox`、`use-mihomo`、`update-mihomo-rules`、`update-mihomo-template`、`add-mihomo-sub`、`del-mihomo-sub`、`mihomo-panel`、`self-update`。也可用 `--mode <模式>` 或环境变量 `PROXY_INSTALL_MODE`。

常用环境变量：

| 环境变量 | 说明 |
|---|---|
| `PROXY_INSTALL_MODE` | 非交互模式（适合 `wget \| sh`） |
| `PROXY_INSTALL_CONFIG` | 等同 `--config`，导入私有配置包（目录或 tar.gz） |
| `PROXY_INSTALL_API_SECRET` | 全新配置的 API secret（任意非空值） |
| `PROXY_INSTALL_SUBSCRIPTION_URL` | Debian/Ubuntu 全新安装、honk / mihomo 首次安装的订阅地址 |
| `PROXY_INSTALL_MIHOMO_SECRET` | mihomo 的 API 密码（Clash 面板登录用；未设置时用 `PROXY_INSTALL_API_SECRET` 或交互输入） |
| `PROXY_INSTALL_MIHOMO_UI` | mihomo 面板：`metacubexd`（默认）/ `yacd` / `zashboard`；交互安装时可选 |
| `PROXY_INSTALL_MIHOMO_REPLACE_CONFIG=1` | mihomo 已有配置时，备份后用标准模板重建 |
| `MIHOMO_VERSION` / `MIHOMO_SHA256` | 覆盖 mihomo 版本及其 `.gz` 的 SHA256 |
| `PROXY_INSTALL_SUB_TAG` | 添加/删除订阅时指定 provider 标签 |
| `PROXY_INSTALL_HONK_LAN_IFACE` | honk LAN 接口；多个用英文逗号分隔（如 `br-lan,eth1`），`none` 表示仅本机出站 |
| `PROXY_INSTALL_HONK_REPLACE_CONFIG=1` | honk 已有配置时备份后用标准模板重建 |
| `PROXY_INSTALL_GITHUB_PROXY` | 临时覆盖 GitHub 加速代理（空字符串=禁用） |
| `PROXY_INSTALL_MIRROR` | 覆盖 GitHub 镜像前缀（空字符串=禁用镜像回退） |
| `SINGBOX_VERSION` / `SINGBOX_SHA256` | 覆盖 reF1nd 版本及其压缩包 SHA256 |
| `OP_YACD_REPO` / `OP_YACD_REF` | 覆盖 Yacd 上游（默认 `MetaCubeX/Yacd`、`gh-pages`） |

旧名 `SINGBOX_INSTALL_*` 与 `OP_SINGBOX_*` 环境变量仍作为兼容别名接受。

## 使用说明

### 代理内核互斥

sing-box（TUN）、mihomo（TUN）与 honk（eBPF）都会接管系统转发、DNS 和路由/内核钩子，**不能同时启用或运行**；同时运行会导致流量重复代理或回环、断网和端口冲突。脚本始终只保留一个引擎处于启用/运行状态，被停用引擎的配置原样保留，可随时切回：

- 安装或切换到 honk / mihomo 前会停止并禁用 sing-box（以及 `dae`）。
- 安装或切换到 sing-box 前会停止并禁用 honk 与 mihomo。
- 切换失败会自动恢复切换前状态；切换时会重启 dnsmasq 清除 FakeIP 缓存。
- honk 模板的 doona 面板固定监听 `0.0.0.0:9527`，mihomo 的 Clash API 面板固定监听 `0.0.0.0:9096`，避免与 sing-box 的 9090/9095 端口冲突。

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

入口为主菜单第 6 项或 `sh install.sh proxy`。内置 `https://github.ddyb.cc/`、`https://ghp.ddyb.cc/`，可添加自定义前缀或清除选择；选择保存在 `/etc/proxy-install/github-proxy`。下载失败会回退默认策略/镜像，但不跳过 SHA256 与配置校验。

### honk（实验性）

- 安装：`sh install.sh honk` 或 honk 菜单第 1 项；OpenWrt/ImmortalWrt 25.12+ 或 Debian/Ubuntu（内核 ≥ 6.12）。
- 首次安装会提示输入主订阅 URL（`sub`），生成 `/etc/honk/config.dae`（权限 0600），并清除 doona 管理员状态（首次打开面板需重新创建管理员）。
- doona 面板：`http://<LAN IP>:9527/ui/`；OpenWrt 可在 LuCI → 服务 → daehonk 管理。
- 重复安装保留现有 `config.dae`；设置 `PROXY_INSTALL_HONK_REPLACE_CONFIG=1` 才会按标准模板重建。
- Steam 下载 CDN 默认直连并使用国内 DNS 解析，商店/社区等仍走代理。

### mihomo（Clash.Meta）

- 安装：`sh install.sh mihomo` 或主菜单 → `3` mihomo 管理菜单 → `1`（OpenWrt 使用 procd；Debian/Ubuntu 使用 systemd）。安装时会先准备本地规则集缓存；下载或校验失败只告警并保留远程规则配置，安装继续，之后可手动运行 `sh install.sh mihomo-rules`。
- 配置模板：`config/mihomo.example.yaml`，仓库内**不包含任何订阅地址或节点**；TUN 协议栈默认使用 mihomo 自研的 `mips` 栈（可选 `system/gvisor/mixed/mips`）；Linux 下通过 `tun.route-exclude-address-set: [cn_ip]` 让大陆 IP 在 nftables 层直接放行、跳过 mihomo 核心（`cn_ip` 规则集等价 `geoip:cn`；`cn_domain` 等价的 `geosite:cn` 已由 `fake-ip-filter` 返回真实 IP，落入 `cn_ip` 时同样绕过，其余仍由规则直连）；首次安装会提示输入：
  - 节点订阅 URL（写入 `proxy-providers.sub`，可用 `PROXY_INSTALL_SUBSCRIPTION_URL` 非交互传入）；
  - API 密码（写入 `secret`，Clash 面板登录用；可用 `PROXY_INSTALL_MIHOMO_SECRET` 或 `PROXY_INSTALL_API_SECRET` 传入）；
  - Clash 面板三选一（按 GitHub 热度）：`MetaCubeXD`（默认，MetaCubeX 官方面板）/ `Yacd` / `Zashboard`；也可用 `PROXY_INSTALL_MIHOMO_UI` 指定。
- 分流规则参考 sing-box 模板：规则集全部使用 `rule-provider`（不依赖 geosite/geoip 数据库），包含 Steam 下载 CDN 直连、游戏平台、AI、YouTube、Google、GitHub、OneDrive、Microsoft（`@cn` 直连）、Apple（`@cn` 直连）、Telegram、国内域名/IP 直连、非国内 QUIC/DoT 拒绝；规则集 URL 自动加上已选 GitHub 加速代理前缀（未选择时默认 `https://gh-proxy.com/`）。
- 策略组与 sing-box 对齐：7 个地区手动组 + 7 个地区自动组（`日本自动`、`香港自动`、`台湾自动`、`狮城自动`、`韩国自动`、`德国自动`、`美国自动`，`url-test` 自动测速）+ `自动选择`；分组定义和各组选项均按 sing-box 顺序排列（服务组、地区手动、地区自动、自动选择、漏网之鱼、GLOBAL）。
- 已有 `/etc/mihomo/config.yaml` 时默认保留；设置 `PROXY_INSTALL_MIHOMO_REPLACE_CONFIG=1` 才会按标准模板重建。
- 面板：`http://<LAN IP>:9096/ui/`；API：`http://<LAN IP>:9096`（请求头 `Authorization: Bearer <API 密码>`）。
- Yacd 面板会自动注入 28 个策略组本地图标（与 sing-box Yacd 图标注入一致，样式块 `mihomo-policy-icons`，图标 PNG 复制到 `/etc/mihomo/ui/assets/policy-icons/`）；MetaCubeXD / Zashboard 直接使用配置中的 `icon` URL。
- 切换面板：菜单 `6` 或 `sh install.sh mihomo-ui`（非交互可用 `PROXY_INSTALL_MIHOMO_UI=metacubexd|yacd|zashboard`），只替换 `/etc/mihomo/ui` 并记录 `ui.name`，保留配置与服务不重启。
- 服务控制：菜单 `7`/`8`/`9` 或 `restart-mihomo`/`stop-mihomo`/`status-mihomo`；重启前会检查其他内核未启用/运行。
- OpenWrt LuCI（服务 → mihomo）：与 sing-box 页面同款布局，提供运行状态/启动停止重启/重载配置、开机自启、版本检查、面板链接、`/etc/mihomo/config.yaml` 的 YAML 语法高亮编辑器（行号、自动缩进、Ctrl+S 保存、全屏、保存前 `mihomo -t` 校验并热加载）以及按级别筛选的服务日志。
- 路径：`/usr/local/bin/mihomo`、`/etc/mihomo/config.yaml`（0600）、`/etc/mihomo/ui/`、`/etc/init.d/mihomo` 或 `/etc/systemd/system/mihomo.service`、`/usr/libexec/mihomo-ctl`（LuCI 后端辅助脚本）。
- 支持 `--config <目录|tar.gz包>` 导入私有 mihomo 配置包（含 `config.yaml`，或 `mihomo/config.yaml`）。
- `sh install.sh mihomo-rules`：与 sing-box 的 `rules` 相同的工作模式——把规则集下载到 `/tmp`，用 `mihomo -t` 校验候选配置后原子替换本地规则缓存；首次会把 `rule-providers` 迁移为 `type: file` 并记录清单 `/etc/mihomo/rules.sources.tsv`；**不创建定时任务**，失败时保留原规则与配置。
- `sh install.sh mihomo-template-update`：与 sing-box 的 `template-update` 相同的工作模式——以已安装的 `/etc/mihomo/config.example.yaml` 为基线，合并新模板的策略组、规则、规则集和 DNS；保留 `proxy-providers`（订阅）、`secret`、面板/API 地址以及自定义策略组/规则/规则集；本地规则模式会先下载缺失规则；无差异时不改配置不重载，热加载失败自动回滚。
- `sh install.sh mihomo-sub-add`（别名 `add-mihomo-sub`）：与 sing-box 的 `sub-add` 相同流程——输入标签与订阅 URL（或设置 `PROXY_INSTALL_SUB_TAG`、`PROXY_INSTALL_SUBSCRIPTION_URL`），预检下载内容（Clash YAML 或 V2Ray 分享链接），写入 `proxy-providers` 后用 `mihomo -t` 校验并原子替换，运行中热加载并验证稳定，失败自动回滚；策略组的 `include-all: true` 会自动包含新节点。
- `sh install.sh mihomo-sub-del`（别名 `del-mihomo-sub`）：与 sing-box 的 `sub-del` 相同流程——按 `PROXY_INSTALL_SUB_TAG` 或交互选择删除 `proxy-providers` 条目并清理策略组 `use:` 引用，至少保留一个订阅，失败自动回滚。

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
| `/usr/local/bin/mihomo` | mihomo 二进制 |
| `/etc/mihomo/` | mihomo 配置 `config.yaml`、面板 `ui/`、`ui.name` |
| `/etc/mihomo/rules/` | mihomo 本地规则集缓存（手动更新） |
| `/etc/mihomo/rules.sources.tsv` | mihomo 规则源清单 |
| `/usr/libexec/proxy-install-mihomo-update-rules` | mihomo 手动规则更新器 |
| `/etc/init.d/mihomo` 或 `/etc/systemd/system/mihomo.service` | mihomo 服务 |

## 备份与卸载

每次安装会在 `/root/proxy-install-backups/<时间戳>-<PID>/` 创建快照，`manifest` 每行格式为 `状态|原路径|备份文件名`。如需恢复，先停止服务再按 `manifest` 拷回。

卸载先停止服务并禁止自启：

```sh
/etc/init.d/sing-box stop
/etc/init.d/sing-box disable
```

然后删除 `/etc/singbox`、二进制、服务脚本、LuCI 文件（OpenWrt）、`/usr/libexec/proxy-install-update-rules`、`/usr/libexec/proxy-install`、`pi` 命令及备份任务对应的 cron 行；Debian/Ubuntu 另需删除 `/etc/cron.d/proxy-install-backup`、`/etc/systemd/system/sing-box.service` 等 systemd 文件并执行 `systemctl daemon-reload`。mihomo 卸载另需停止并禁用服务，删除 `/etc/mihomo`、`/usr/local/bin/mihomo`、`/etc/init.d/mihomo` 或 `/etc/systemd/system/mihomo.service`、`/usr/local/libexec/mihomo-wait-wan`、`/usr/libexec/proxy-install-mihomo-update-rules`。详情可查看安装前的备份目录。

## 安全注意事项

- 不要提交 `/etc/singbox/config.json`、订阅 URL、API secret、`/etc/honk/config.dae`、`honk.db` 或完整备份目录到公开仓库。
- 订阅 URL 在终端输入或命令参数中可能可见，请只在可信环境操作。
- 建议仅在可信局域网使用管理端口（sing-box 9090/9095、mihomo 9096、honk 9527），对外暴露前自行配置防火墙和强 secret。
