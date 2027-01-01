<p align="center">
  <img src="docs/assets/banner.svg" alt="lin-sb — sing-box 一键部署" width="880">
</p>

<p align="center">
  <strong>sing-box 一键部署脚本。一条命令装好节点、证书和订阅，终端菜单 <code>sb</code> 管理全部功能。</strong>
</p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0-blue.svg" alt="License: GPL-3.0"></a>
  <img src="https://img.shields.io/badge/shell-bash-4EAA25.svg" alt="Shell: bash">
  <img src="https://img.shields.io/badge/core-sing--box-5e6ad2.svg" alt="Core: sing-box">
</p>

## 适合谁

- 有自己的 VPS 和域名，想自己部署节点，不想手动拼配置、签证书、维护订阅
- 有多台机器，需要中转（本机作中转、另一台作出口）或多机统一管理
- 想给访客发独立的分享链接，随时能删掉吊销，不影响自己的凭据

## 功能

| | |
|---|---|
| **多协议** | Reality / Hysteria2 / TUIC / AnyTLS（google 模板）；standard 模板另含 VMess-WS + Argo 隧道 |
| **正规证书** | 自动签发与续期。默认 HTTP 验证（域名灰云解析到本机、80 端口放行）；80 被封时贴自己的 Cloudflare API token 走 DNS 验证 |
| **HTTPS 订阅** | 单机订阅自动生成，Clash/Mihomo 与 sing-box 两种格式，节点名带国旗 |
| **中转** | 本机作中转、另一台作出口。首次粘贴出口 Reality 链接自动解析保存，之后只输出口 IP |
| **分享链接** | 访客独立凭据，只含直连节点，删掉即吊销 |
| **新机放行** | 全新机器自动放行 root 密钥登录（GCP 等默认 `PermitRootLogin no` 的情况） |

### 两个模板怎么选

| 模板 | 包含 | 适合 |
|---|---|---|
| `google` | Reality / Hysteria2 / TUIC / AnyTLS | 谷歌云等机器，四件套够用 |
| `standard` | google 全部 + VMess-WS + Argo 隧道 | 非谷歌机器，需要 Argo 兜底 |

## 安装

**第一步**，先把域名灰云解析到 VPS（Cloudflare 里建 A 记录指向本机 IP，代理状态选「仅 DNS」）。

**第二步**，在 VPS 上运行：

```bash
curl -fsSL https://raw.githubusercontent.com/hyemw/lin-sb/main/lin-sb.sh -o /root/lin-sb.sh && bash /root/lin-sb.sh
```

无参数进菜单，按提示选模板、填域名。也可以带参数一次装完：

```bash
bash /root/lin-sb.sh --template google --domain <你的域名> --name <机器名>
```

**第三步**，装完输入 `sb` 打开菜单，选 `3` 查看节点与订阅链接，导入客户端即可。

## 菜单一览

装完后随时输入 `sb`：

| 按键 | 功能 | 按键 | 功能 |
|---|---|---|---|
| `1` | 安装 | `6` | 卸载 |
| `2` | 状态 | `8` | 中转 |
| `3` | 节点与订阅链接 | `9` | Argo 隧道 |
| `4` | 轮换凭据 | `10` | 分享链接 |
| `5` | 更新核心 | `0` | 退出 |

## 说明

- **核心版本固定并校验 SHA256**，菜单 `5` 更新核心，不会偷偷换版本
- **凭据幂等保存，重装不换**；菜单 `4` 轮换后旧链接立即失效
- **Cloudflare token 只在你现场贴入时使用**，不内置、不上传
- 80 端口被封时，安装流程会让你贴 Cloudflare API token 改走 DNS 验证签证书

## 许可

GPL-3.0，见 [LICENSE](LICENSE)。
