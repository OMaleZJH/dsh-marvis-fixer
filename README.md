# DSH Marvis Fixer

> ## ⚠️ 先看这里：适用边界
>
> - **仅支持 Windows 10/11**。工具在 macOS / Linux 上会直接返回 `requires Windows` 错误，不做任何改动（不会静默失败）。
> - **需要 DeepSeek Harness 0.2.2-rc.x**（依赖其 `dsh-tools` 工具注册 API）。更早或差异较大的版本可能无法注册工具。
> - **只修复"代理/DNS/软件启动"层面的问题**，每个动作依赖目标软件已安装：
>   - `chrome_proxy` 需要 Google Chrome 装在标准路径；
>   - `antigravity_proxy` / `antigravity_repatch` 需要已安装 Antigravity；
>   - `proxy_restart` 需要有 Clash 系代理内核（如 Clash Verge / FlClash / 飞鸟 ApexCore）在监听混合端口。
> - 缺失依赖时脚本会返回明确的 `error` 状态，**不会崩溃也不会假装成功**。
> - 改系统代理注册表、结束进程等操作**可能需要管理员权限**；权限不足会返回明确错误。
>
> 如果你的环境不符合上面几条，这个插件帮不上忙——这不是故障，是设计范围。

一个 DeepSeek Harness (DSH) Host 插件，为你的 DSH Agent 增加一个 `marvis_fix` 工具，用来一键修复 Windows 上反复出现的网络/代理问题。

这些问题来自真实排障过程：腾讯 Marvis 风控、Chrome 打不开 Google、Google Antigravity 登录失败区域限制、以及 Antigravity 的 TLS 握手超时。插件把这些修复动作封装成幂等、可重复执行的工具。

## 它解决什么问题

同一台电脑上，多个软件对"代理"的需求互相冲突：

- **Google 系软件**（Antigravity 的 Go 后端）只认 `HTTP_PROXY`/`HTTPS_PROXY` 环境变量，必须走代理才能访问 Google。
- **腾讯系软件**（Marvis、QQ）一旦登录流量走代理出口 IP，就触发风控（`account ineligible` / `登录态已过期`）。
- **Chrome** 会被 SwitchyOmega 之类扩展强制设成 `direct` 直连，绕开系统代理后命中被污染的 DNS（`www.google.com` → `127.0.0.1`），搜索页永远转圈。
- **代理节点**卡顿时，Go 后端的 TLS 握手会超时（`TLS handshake timeout`）。

本插件用"按目标隔离"的方式解决这些冲突，而不是一刀切的全局代理。

## 安装

在 DSH 中通过插件管理器安装本仓库目录即可。安装后 `marvis_fix` 工具会自动出现在 Agent 的工具列表里。

```sh
# Web / CLI 通用（把路径替换成你克隆的位置）
dsh plugin add file:./dsh-marvis-fixer
```

也可以在 DSH Web 界面的 **插件 → 添加插件 → 本地目录** 选择本目录。

## 使用

直接在对话里让你（或你的 Agent）调用 `marvis_fix` 工具，指定 `target`：

| target | 用途 | 对应症状 |
|---|---|---|
| `status` | 查看系统代理、环境变量代理、DNS、代理内核状态 | 先诊断再说 |
| `tencent_direct` | 关闭系统代理 + 清空代理环境变量 + 刷 DNS | Marvis/QQ 风控、要重新登录 |
| `chrome_proxy` | 用 `--proxy-server` 强制代理重启 Chrome | Google 搜索卡住转圈 |
| `antigravity_proxy` | 用专用启动器给 Antigravity 单独注入代理 | Antigravity 登录/请求失败 |
| `antigravity_repatch` | 检测并重新打区域校验绕过补丁 | `account is ineligible / not available in your location` |
| `proxy_restart` | 重启 Clash 系代理内核，重新选线 | `TLS handshake timeout`、节点卡顿 |
| `dns_flush` | 清理 DNS 缓存 | DNS 污染、解析异常 |

可选参数：

- `proxy_port`（整数，默认 `7890`）：代理混合端口。
- `antigravity_exe`（字符串）：Antigravity.exe 绝对路径，默认 `%LOCALAPPDATA%\Programs\antigravity\Antigravity.exe`。

示例（对 Agent 说）：

> 用 marvis_fix 的 tencent_direct 修一下 Marvis 风控，然后用 antigravity_proxy 单独给反重力开代理。

## 典型修复流程

1. **Marvis 风控** → `tencent_direct`，然后重开 Marvis 用 QQ/微信登录。
2. **Google 搜不了** → `chrome_proxy`，Chrome 会以强制代理参数重启。以后都从生成的启动器打开。
3. **Antigravity 区域限制** → `antigravity_repatch` 再 `antigravity_proxy`。
4. **Antigravity TLS 超时** → `proxy_restart` 再 `antigravity_proxy`。
5. 任何时候都可以先 `status` 看当前状态。

## 工作原理

- 工具在宿主进程内运行（Node `child_process`），每个 `target` 对应 `scripts/` 下一个独立的 `.ps1`。
- 所有脚本幂等，输出统一的结构化 JSON 状态。
- `antigravity_repatch` 自带 Python 补丁器（`scripts/patchlib/repatch.py`），不依赖外部仓库，用字节签名匹配，能跨 Antigravity 版本更新工作，写前自动备份 `.agybak`。
- `antigravity_proxy` 会生成一个仅给 Antigravity 用的 `.bat` 启动器，把代理变量限制在该子进程内，不污染全局环境。

## 平台与支持

- 仅支持 **Windows**（大部分操作依赖 WinINET 注册表、`powershell.exe`、`taskkill`）。
- 依赖 DSH `0.2.2-rc.5`（`dsh-tools` 工具注册 API）。
- 修改系统代理注册表、结束进程等操作可能需要管理员权限；脚本会返回明确错误而不会崩溃。

## 许可

MIT。内置的 Antigravity 补丁字节签名改编自 [open-antigravity-patcher](https://github.com/AvenCores/open-antigravity-patcher)（GPL-3.0）/ [eligibility-antigravity-patcher](https://github.com/QNIX-Dev/eligibility-antigravity-patcher)（MIT）——仅引用签名常量与算法思路，署名见原项目。
