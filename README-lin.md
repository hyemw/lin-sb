# lin-sb 操作说明（Lin 版 sing-box 一键部署）

基于 yonggekkk/sing-box-yg 复刻改造（GPLv3）。一键是默认路径最短，菜单和基本操作全部保留。

## 新机器安装（所有机器统一一条命令）
```bash
curl -fsSL https://raw.githubusercontent.com/hyemw/sing-box-yg/main/lin-sb.sh -o /root/lin-sb.sh && bash /root/lin-sb.sh
```
选 1 安装 → 选模板（1 非谷歌全套 / 2 谷歌四件套）→ 填域名 → 机器名回车采用建议名。
脚本自动：Cloudflare 解析检查提醒（灰云）、签证书、装核心、五协议、订阅服务，装完输出单机 HTTPS 订阅链接。

前提：域名已在 Cloudflare 建 A 记录指向本机，代理状态灰云（仅 DNS）。没建的话脚本会停下来提醒，可贴 API token 自动建。

## 菜单（SSH 进去输 sb）
1. 一键安装 2. 查看状态 3. 查看节点链接 4. 轮换凭据（旧链接全失效，泄露时用）
5. 更新核心 6. 卸载 7. 查看订阅链接 8. 添加中转出口 9. 开启 Argo 隧道 0. 退出

谷歌云机器菜单完全相同，中转和 Argo 不想用就不选。

## 菜单 8 中转出口（美国 VPS 作最后出口）
1. 先在出口机（美国 VPS）装好本脚本，输 `sb` 选 3，复制第一条 `vless://` Reality 链接
2. 回到中转机选 8，输入出口 IP（例 35.212.239.243），再把那条链接整条粘贴进来
3. 脚本自动解析保存，以后只需输入出口 IP
4. 中转节点在本机 8444 端口，`sb` 选 3 查看，名字带 Relay-US，出口 IP 为美国机

## 菜单 9 Argo 隧道
- 1 临时隧道：trycloudflare 域名，重启会变，变了重选 9 刷新
- 2 固定隧道：自己域名永久不变。先在 Cloudflare Zero Trust 建隧道，
  把域名服务地址设为 `http://localhost:2053`，复制 Token，
  回菜单 9 选 2，填域名和 Token

## 端口模板（全队统一）
Reality 443/tcp、AnyTLS 8443/tcp、VMess-WS 2053/tcp、中转 8444/tcp、
Hy2 443/udp 跳跃 20000-20999、TUIC 8443/udp 跳跃 21000-21999、
订阅 HTTPS 29897/tcp 随机路径、SSH 22。
