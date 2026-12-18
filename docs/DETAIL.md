# 网络环境修复器

一个 DSH Host 插件，为你的 Agent 增加一个 `marvis_fix` 工具，用一组幂等脚本修复 Windows 上反复出现的代理与网络问题。

## 功能

运行 `marvis_fix` 工具并指定 `target`：

- **status**：诊断系统代理、环境代理、DNS 与代理内核状态
- **tencent_direct**：关闭系统代理、清空代理环境变量，解决腾讯 Marvis / QQ 的 IP 风控
- **chrome_proxy**：用强制代理参数重启 Chrome，解决 Google 搜索卡住
- **antigravity_proxy**：用专用启动器单独给 Antigravity 注入代理，不影响其他软件
- **antigravity_repatch**：检测并重打 Antigravity 区域校验绕过补丁
- **proxy_restart**：重启代理内核重新选线，解决 TLS 握手超时
- **dns_flush**：清理 DNS 缓存

## 使用流程

先调用 `status` 看状态，再按症状选择对应 `target`。每个脚本都幂等，输出结构化 JSON 结果。

仅支持 Windows，依赖 DSH 0.2.2-rc.5。
