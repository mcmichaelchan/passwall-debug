# OpenAI 域名分流说明

## 📋 `geosite:openai` 包含的域名

根据 v2ray-rules-dat 项目，`geosite:openai` 通常包含以下域名：

### 核心域名
- `openai.com` (及所有子域名)
- `chatgpt.com` (及所有子域名)
- `oaistatic.com` (静态资源)
- `oaiusercontent.com` (用户内容)

### 常见子域名
```
chat.openai.com          # ChatGPT Web 界面
api.openai.com           # API 端点
auth.openai.com          # 认证服务
platform.openai.com      # 开发者平台
cdn.oaistatic.com        # CDN 静态资源
ab.chatgpt.com           # A/B 测试
*.chatgpt.com            # 所有 ChatGPT 子域名
```

### 从你的 Xray 日志确认的域名
```
✓ chat.openai.com        # 已匹配，走代理
✓ ab.chatgpt.com         # 已匹配，走代理
```

## 📱 手机 ChatGPT 应用问题诊断

### 可能的原因

#### 1. DNS 缓存问题
手机 APP 可能缓存了 DNS 结果，需要：
- 重启 ChatGPT 应用
- 或重启手机
- 或切换手机的网络（关闭再打开 WiFi）

#### 2. 应用使用了 DoH/DoT (DNS over HTTPS/TLS)
某些应用内置 DNS，绕过了系统 DNS：
- ChatGPT iOS/Android 应用可能使用内置 DNS
- 这些 DNS 查询不会经过路由器的 DNS 代理

#### 3. 证书验证问题
应用可能检测到 MITM 或代理：
- 需要确保使用透明代理（Xray）而不是 HTTP 代理
- 检查是否有证书验证失败

#### 4. IP 直连
应用可能直接使用 IP 而不是域名：
- 需要检查应用是否硬编码了 IP 地址
- 这种情况需要在分流规则中添加 IP 段

## 🔍 实时诊断步骤

### 步骤 1: 打开实时日志监控

在路由器上运行：
```bash
ssh root@192.168.100.1
tail -f /tmp/passwall_xray_error.log | grep "sniffed domain"
```

### 步骤 2: 打开手机 ChatGPT 应用

在另一个终端或等待几秒后，查看日志输出。

**如果看到 OpenAI 相关域名**：
```
[Info] app/dispatcher: sniffed domain: ios.chat.openai.com
[Info] app/dispatcher: taking detour [default] for [tcp:ios.chat.openai.com:443]
```
→ 说明应用正在连接，但可能节点有问题

**如果什么都没看到**：
→ 说明应用使用了：
  - 内置 DNS (DoH/DoT)
  - 或 IP 直连
  - 或走了系统代理而非透明代理

### 步骤 3: 检查手机网络设置

确保手机：
1. 连接到家里的 WiFi
2. WiFi 网关是路由器 IP: `192.168.100.1`
3. DNS 服务器也是路由器 IP: `192.168.100.1`

**iOS 检查方法**：
设置 → WiFi → (i) → 配置 DNS → 自动

**Android 检查方法**：
设置 → WiFi → 长按网络 → 修改网络 → 高级选项 → DNS1 设为路由器 IP

## 🛠️ 解决方案

### 方案 1: 添加更多域名规则（推荐）

手机应用可能使用特殊的子域名，添加通配符规则：

```bash
ssh root@192.168.100.1

# 添加到自定义规则
cat >> /usr/share/passwall/rules/proxy_host << EOF
openai.com
chatgpt.com
oaistatic.com
oaiusercontent.com
openaiapi-site.azureedge.net
ios.chat.openai.com
android.chat.openai.com
EOF

# 重启服务
/etc/init.d/passwall restart
```

### 方案 2: 使用全局代理模式测试

临时切换到全局代理，看是否能解决：

```bash
ssh root@192.168.100.1

# 切换到全局代理
uci set passwall.@global[0].tcp_proxy_mode='global'
uci set passwall.@global[0].udp_proxy_mode='global'
uci commit passwall
/etc/init.d/passwall restart

# 测试手机应用
# 如果可以，说明是分流规则问题
# 如果还不行，说明是节点或其他问题

# 测试后改回分流模式
uci set passwall.@global[0].tcp_proxy_mode='chnroute'
uci set passwall.@global[0].udp_proxy_mode='chnroute'
uci commit passwall
/etc/init.d/passwall restart
```

### 方案 3: 在 LuCI 界面配置分流规则

1. 登录 LuCI: http://192.168.100.1
2. 进入: **服务 → PassWall → 分流规则**
3. 找到 **OpenAI** 分流
4. 点击 **编辑**
5. 在域名列表中添加：
   ```
   domain:openai.com
   domain:chatgpt.com
   domain:oaistatic.com
   domain:oaiusercontent.com
   full:ios.chat.openai.com
   full:android.chat.openai.com
   ```
6. 保存并应用

### 方案 4: 启用 UDP 代理（重要！）

ChatGPT 应用可能使用 QUIC (HTTP/3)，需要 UDP 代理：

检查 UDP 代理是否启用：
```bash
ssh root@192.168.100.1
uci show passwall.@global[0] | grep udp
```

应该看到：
```
passwall.cfg013fd6.udp_proxy_mode='chnroute'
passwall.cfg013fd6.udp_node='tcp'
```

如果 `udp_proxy_mode` 是 `disable`，修改为：
```bash
uci set passwall.@global[0].udp_proxy_mode='chnroute'
uci commit passwall
/etc/init.d/passwall restart
```

## 📊 验证测试

### 测试 1: 从路由器测试
```bash
ssh root@192.168.100.1
curl -I https://chat.openai.com
curl -I https://api.openai.com
```

应该都返回 HTTP 200 或 308。

### 测试 2: 从电脑浏览器测试
打开浏览器访问：
- https://chat.openai.com
- https://chatgpt.com

应该可以正常访问。

### 测试 3: 从手机浏览器测试
**在手机浏览器**（不是应用）访问：
- https://chat.openai.com

如果浏览器可以，但应用不行，说明应用有特殊处理。

## 🔧 高级调试

### 抓包分析应用连接

如果以上方法都不行，需要抓包看应用实际连接了什么：

```bash
ssh root@192.168.100.1

# 安装 tcpdump (如果没有)
opkg update && opkg install tcpdump

# 抓取手机的流量（假设手机 IP 是 192.168.1.100）
tcpdump -i br-lan host 192.168.1.100 and port 443 -w /tmp/chatgpt.pcap

# 在手机上打开 ChatGPT 应用
# 等待 30 秒
# Ctrl+C 停止抓包

# 分析抓包文件
tcpdump -r /tmp/chatgpt.pcap -nn | grep -E 'openai|chatgpt'
```

### 检查是否走了代理

```bash
# 查看连接统计
nft list ruleset | grep -A 5 "counter packets"

# 查看 Xray 连接
tail -50 /tmp/passwall_xray_error.log | grep "tunneling request"
```

## 📝 总结

### 最可能的原因
1. **手机 DNS 缓存** - 重启应用/手机
2. **应用使用 DoH/DoT** - 无法拦截，需要用 IP 规则或全局代理
3. **UDP 未代理** - 启用 UDP 代理
4. **应用特殊域名** - 添加通配符规则

### 推荐操作顺序
1. ✅ 先测试手机浏览器能否访问 chat.openai.com
2. ✅ 开启实时日志，看应用连接了什么
3. ✅ 启用 UDP 代理
4. ✅ 临时切换到全局代理测试
5. ✅ 如果全局代理可以，说明是分流规则问题，添加更多域名

### 需要的信息
如果还是不行，请提供：
- 手机操作系统 (iOS/Android)
- ChatGPT 应用版本
- 手机浏览器是否能访问 ChatGPT
- Xray 日志中是否出现 OpenAI 相关域名
