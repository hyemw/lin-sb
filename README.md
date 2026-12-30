# lin-sb

Lin 专属 sing-box 一键部署脚本（私有仓库，个人使用）。

一条命令装好：Reality / Hysteria2 / TUIC / AnyTLS（谷歌模板）或全套含 VMess-WS + Argo（标准模板），正规证书自动签发续期，订阅链接自动生成，终端菜单 `sb` 管理全部功能：状态、节点与订阅、分享链接、中转、Argo、轮换凭据、更新核心、卸载。

## 安装

新机器先按管理手册第 0 节装好终端密钥，再下载脚本运行（私有仓库，下载需 GitHub 认证）：

```bash
curl -fsSL -H "Authorization: Bearer <GitHub令牌>" https://raw.githubusercontent.com/hyemw/lin-sb/main/lin-sb.sh -o /root/lin-sb.sh
bash /root/lin-sb.sh --template google --domain <你的灰云域名> --name <机器名>
```

或无参数运行进菜单：`bash /root/lin-sb.sh`

## 证书

默认 HTTP 验证自动签正规证书（域名灰云解析到本机、80 放行）。80 被封时菜单提示输专属密码解锁内置 Cloudflare 令牌，走 DNS 验证。

## 许可

GPL-3.0，见 LICENSE。
