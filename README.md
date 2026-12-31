# lin-sb

sing-box 一键部署脚本。一条命令装好节点、证书和订阅，终端菜单 `sb` 管理全部功能。

## 功能

- 协议：Reality / Hysteria2 / TUIC / AnyTLS（google 模板）；standard 模板另含 VMess-WS + Argo 隧道
- 正规证书自动签发与续期：默认 HTTP 验证（域名灰云解析到本机、80 端口放行）；80 被封时贴自己的 Cloudflare API token 走 DNS 验证
- 单机 HTTPS 订阅自动生成（Clash/Mihomo 与 sing-box 两种格式），节点名带国旗
- 菜单：1 安装 / 2 状态 / 3 节点与订阅链接 / 4 轮换凭据 / 5 更新核心 / 6 卸载 / 8 中转 / 9 Argo 隧道 / 10 分享链接 / 0 退出
- 中转：本机作中转、另一台作出口，首次粘贴出口 Reality 链接自动解析保存，之后只输出口 IP
- 分享链接：访客独立凭据，只含直连节点，删掉即吊销
- 全新机器自动放行 root 密钥登录（GCP 等默认 PermitRootLogin no 的情况）

## 安装

先把域名灰云解析到 VPS，再运行：

```bash
curl -fsSL https://raw.githubusercontent.com/hyemw/lin-sb/main/lin-sb.sh -o /root/lin-sb.sh && bash /root/lin-sb.sh
```

无参数进菜单，按提示选模板、填域名。也可以带参数：

```bash
bash /root/lin-sb.sh --template google --domain <你的域名> --name <机器名>
```

装完输入 `sb` 打开菜单，选 3 查看节点与订阅链接。

## 说明

- 核心版本固定并校验 SHA256，菜单 5 更新核心
- 凭据幂等保存，重装不换；菜单 4 轮换后旧链接立即失效
- Cloudflare token 只在你现场贴入时使用，不内置、不上传

## 许可

GPL-3.0，见 LICENSE。
