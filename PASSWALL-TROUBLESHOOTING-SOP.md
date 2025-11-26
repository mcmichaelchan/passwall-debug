# PassWall故障诊断标准操作程序 (SOP)

## 📋 概述

本SOP提供OpenWrt PassWall代理故障的系统化诊断流程，特别针对"间歇性访问失败"和"VPN检测"问题。

## 🌐 网络链路架构

### 正常工作链路（手机ShadowRocket）
```
手机App → ShadowRocket(VMess客户端) → 代理节点 → 目标网站
        ↓
    - 单一VMess连接，原生TLS指纹
    - 移动网络IP，动态分配
    - 直连模式，无透明代理
    - 连接复用和稳定性更好
```

### 问题链路（路由器PassWall）
```
设备 → 路由器 → iptables/nftables重定向 → Xray/Sing-box → 代理节点 → 目标网站
     ↓        ↓                    ↓              ↓
  - 家庭宽带IP  - 透明代理劫持        - 可能的指纹差异  - 连接池管理复杂
  - 固定IP     - 多设备共享连接      - 检测特征明显   - 连接重置频繁
```

## 🔧 诊断工具和命令

### SSH连接
```bash
sshpass -p '密码' ssh -o StrictHostKeyChecking=no root@192.168.100.1
```

### 关键文件路径
- Xray错误日志：`/tmp/passwall_xray_error.log`
- PassWall主日志：`/tmp/log/passwall.log`
- Xray配置：`/tmp/etc/passwall/TCP_UDP_SOCKS.json`
- 规则文件：`/usr/share/passwall/rules/`

## 📊 诊断流程SOP

### 阶段1：基础状态检查 (5分钟)

#### 1.1 服务状态检查
```bash
# 检查PassWall相关进程
ps w | grep -E "xray|sing-box|passwall" | grep -v grep

# 检查监听端口
netstat -tlnp | grep 1041

# 检查服务状态
/etc/init.d/passwall status
```

#### 1.2 网络连通性测试
```bash
# 测试节点连通性
ping 67.209.181.164

# 测试DNS解析
nslookup claude.ai 127.0.0.1
nslookup chat.openai.com 127.0.0.1

# 测试基本HTTP访问
curl -I --connect-timeout 10 https://www.google.com
```

**判断标准：**
- ✅ 进程正常运行，端口监听正常
- ✅ 节点可达，DNS解析正确
- ❌ 任何一项异常都进入问题修复阶段

---

### 阶段2：日志深度分析 (10分钟)

#### 2.1 收集最新日志
```bash
# 获取最新100行错误日志
tail -100 /tmp/passwall_xray_error.log > /tmp/recent_errors.log

# 获取最新PassWall日志
tail -50 /tmp/log/passwall.log > /tmp/recent_passwall.log
```

#### 2.2 分析AI网站访问记录
```bash
# 搜索AI相关域名访问记录
grep -E "(claude|openai|anthropic|chatgpt)" /tmp/passwall_xray_error.log | tail -20

# 分析访问时间模式
grep "claude.ai" /tmp/passwall_xray_error.log | grep "taking detour" | tail -10
```

#### 2.3 分析连接失败模式
```bash
# 搜索连接错误
grep -E "failed|error|timeout|refused|connection reset" /tmp/passwall_xray_error.log | tail -10

# 统计失败类型
grep "connection reset by peer" /tmp/passwall_xray_error.log | wc -l
grep "broken pipe" /tmp/passwall_xray_error.log | wc -l
grep "timeout" /tmp/passwall_xray_error.log | wc -l
```

**判断标准：**
- ✅ AI网站正确路由到`[default]`代理
- ✅ 无大量连接错误记录
- ❌ 存在`connection reset by peer` = 客户端断开问题
- ❌ 存在`timeout` = 网络连接问题

---

### 阶段3：分层诊断 (15分钟)

#### 3.1 DNS层诊断
```bash
# 测试AI网站DNS解析
nslookup claude.ai 127.0.0.1
nslookup chat.openai.com 127.0.0.1
nslookup www.google.com 127.0.0.1

# 检查DNS配置
uci show passwall | grep dns
cat /tmp/resolv.conf

# 对比外部DNS
nslookup claude.ai 8.8.8.8
```

**问题判断：**
- ✅ 本地和外部DNS解析一致
- ❌ 解析结果不一致 = DNS劫持问题
- ❌ 解析到错误IP = DNS污染问题

#### 3.2 TCP连接层诊断
```bash
# 测试目标网站TCP连接
timeout 5 nc -zv claude.ai 443
timeout 5 nc -zv chat.openai.com 443

# 测试代理节点连接
timeout 5 nc -zv 67.209.181.164 5673

# 检查透明代理规则
iptables -t nat -L -n | grep PASSWALL 2>/dev/null || nft list ruleset | grep passwall
```

**问题判断：**
- ✅ TCP连接能正常建立
- ❌ 连接超时 = 网络连通性问题
- ❌ 代理规则异常 = 配置问题

#### 3.3 TLS握手层诊断
```bash
# 测试TLS握手
openssl s_client -connect claude.ai:443 -servername claude.ai < /dev/null 2>/dev/null | grep "Verification"
openssl s_client -connect chat.openai.com:443 -servername chat.openai.com < /dev/null 2>/dev/null | grep "Verification"

# 详细TLS测试
curl -v --connect-timeout 10 https://claude.ai 2>&1 | grep -E "TLS|SSL|handshake"
```

**问题判断：**
- ✅ TLS握手成功，证书验证通过
- ❌ 证书验证失败 = TLS配置问题
- ❌ 握手超时 = 网络或防火墙问题

#### 3.4 应用层诊断
```bash
# 测试HTTP请求
curl -I -s --connect-timeout 10 https://claude.ai | head -3
curl -I -s --connect-timeout 10 https://chat.openai.com | head -3

# 检查HTTP返回码
curl -s -o /dev/null -w "%{http_code}" https://claude.ai
curl -s -o /dev/null -w "%{http_code}" https://chat.openai.com
```

**问题判断：**
- ✅ HTTP 200/301/302 = 正常
- ❌ HTTP 403/401 = 访问被拒绝
- ❌ HTTP 429 = 请求频率限制
- ❌ 连接超时 = 应用层问题

---

### 阶段4：VPN检测分析 (10分钟)

#### 4.1 TLS指纹分析
```bash
# 检查当前TLS配置
cat /tmp/etc/passwall/TCP_UDP_SOCKS.json | grep -A 20 "streamSettings"

# 检查指纹设置
uci show passwall | grep fingerprint

# 检查代理后端
uci show passwall | grep vmess_type
```

#### 4.2 连接行为分析
```bash
# 分析连接重置模式
grep "connection reset by peer" /tmp/passwall_xray_error.log | head -5

# 检查客户端IP分布
grep "connection reset" /tmp/passwall_xray_error.log | grep -o "192\.168\.100\.[0-9]*" | sort | uniq -c

# 分析时间间隔
grep "claude.ai" /tmp/passwall_xray_error.log | grep "tunneling request" | awk '{print $1" "$2}' | tail -10
```

**VPN检测判断标准：**
- ✅ 正常连接断开 = 网络问题
- ❌ 大量`connection reset by peer` = 可能VPN检测
- ❌ 特定网站失败 = 针对性封锁
- ❌ 固定时间间隔失败 = 行为分析检测

---

## 🛠️ 问题解决方案

### 问题类型1：DNS解析问题
```bash
# 方案A：更新DNS服务器
uci set passwall.@global[0].remote_dns='8.8.8.8'
uci set passwall.@global[0].up_trust_dns='tcp://1.1.1.1'
uci commit passwall
/etc/init.d/passwall restart

# 方案B：强制更新规则
/usr/share/passwall/rule_update.sh
/etc/init.d/passwall restart
```

### 问题类型2：连接稳定性问题
```bash
# 方案A：优化连接参数
uci set passwall.@global[0].tcp_node_connect_timeout=30
uci set passwall.@global[0].mux='1'
uci set passwall.@global[0].mux_concurrency=4
uci commit passwall
/etc/init.d/passwall restart

# 方案B：切换到更稳定节点
uci show passwall | grep remarks | grep -v myshunt
# 选择另一个节点ID
uci set passwall.@global[0].tcp_node='节点ID'
uci commit passwall
/etc/init.d/passwall restart
```

### 问题类型3：VPN检测问题（最常见）
```bash
# 方案A：切换到Sing-box（推荐）
uci set passwall.@global_subscribe[0].vmess_type="sing-box"
uci commit passwall
/etc/init.d/passwall restart

# 方案B：启用TLS指纹伪装
uci set passwall.节点ID.fingerprint="chrome"
uci set passwall.节点ID.tls='1'
uci commit passwall
/etc/init.d/passwall restart

# 方案C：切换代理模式
uci set passwall.@global[0].tcp_proxy_mode='global'
uci set passwall.@global[0].udp_proxy_mode='global'
uci commit passwall
/etc/init.d/passwall restart
```

### 问题类型4：配置问题
```bash
# 重置PassWall配置
cp /etc/config/passwall /etc/config/passwall.backup
/etc/init.d/passwall stop
rm -rf /tmp/etc/passwall/*
/etc/init.d/passwall start
```

---

## 📊 成功率验证

### 验证测试
```bash
# 连续测试10次
success=0
for i in {1..10}; do
    if curl -s -o /dev/null -w "%{http_code}" https://claude.ai | grep -E "200|301|302" > /dev/null; then
        ((success++))
    fi
    sleep 2
done
echo "成功率: $success/10"

# 测试ChatGPT
success=0
for i in {1..10}; do
    if curl -s -o /dev/null -w "%{http_code}" https://chat.openai.com | grep -E "200|301|302" > /dev/null; then
        ((success++))
    fi
    sleep 2
done
echo "ChatGPT成功率: $success/10"
```

### 监控日志
```bash
# 实时监控错误日志
tail -f /tmp/passwall_xray_error.log | grep -E "claude|openai|failed"

# 监控连接状态
watch -n 2 'ps w | grep xray'
```

---

## 🚨 应急处理

### 快速回滚
```bash
# 如果切换后问题更严重，快速回滚
uci set passwall.@global_subscribe[0].vmess_type="xray"
uci commit passwall
/etc/init.d/passwall restart
```

### 紧急重启
```bash
# 完全重启PassWall服务
/etc/init.d/passwall stop
sleep 5
/etc/init.d/passwall start

# 清理缓存
rm -rf /tmp/etc/passwall/*
/etc/init.d/passwall restart
```

---

## 📝 记录模板

### 诊断记录
```
日期：2025-XX-XX
问题现象：Claude/ChatGPT访问失败，5次只有1次成功

基础检查：
- 服务状态：✅/❌
- 端口监听：✅/❌
- DNS解析：✅/❌

日志分析：
- AI网站路由：✅正确/[default]/❌错误
- 连接错误：connection reset by peer (X次)
- 失败模式：客户端断开/服务器断开/超时

问题定位：
- DNS层：✅/❌
- TCP层：✅/❌
- TLS层：✅/❌
- 应用层：✅/❌
- VPN检测：✅疑似/❌排除

解决方案：
- 采取方案：[方案编号]
- 执行命令：[具体命令]
- 结果：✅成功/❌失败

验证结果：
- 修复前成功率：X/10
- 修复后成功率：Y/10
- 改善程度：提升/下降/无变化
```

---

## 🎯 常见问题快速对照

| 现象 | 可能原因 | 快速解决方案 |
|------|----------|--------------|
| 所有网站都无法访问 | 服务未启动 | `/etc/init.d/passwall restart` |
| DNS解析到错误IP | DNS污染 | 更换DNS服务器 |
| 特定网站403错误 | VPN检测 | 切换到Sing-box |
| connection reset by peer | 连接管理问题 | 启用MUX或切换节点 |
| 5次只有1次成功 | TLS指纹识别 | 启用指纹伪装 |
| 手机正常路由器异常 | 透明代理检测 | 切换代理模式 |

---

**SOP版本：** v1.0
**最后更新：** 2025-11-26
**适用范围：** OpenWrt PassWall间歇性访问故障诊断