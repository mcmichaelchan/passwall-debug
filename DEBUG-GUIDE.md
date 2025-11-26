# OpenWrt Passwall 调试指南

本指南提供了两个脚本来帮助你诊断和修复 Passwall 常见问题。

## 你遇到的问题

1. ✗ 一旦切到 Xray 分流模式,无法翻墙
2. ✗ 部分网站 DNS 解析失败
3. ✗ ChatGPT, Claude 等不能正常使用

## 使用方法

### 通过 LuCI Web 界面操作

由于你无法 SSH 连接,需要通过 LuCI 的终端功能执行命令:

1. 登录 LuCI Web 界面 (通常是 http://192.168.1.1)
2. 导航到: **系统 → TTYD 终端** 或 **系统 → 管理**
3. 如果没有终端选项,安装 ttyd: `opkg update && opkg install ttyd luci-app-ttyd`

### 步骤 1: 上传脚本到路由器

**方法 A: 通过 LuCI 文件管理器**
1. 在 LuCI 中安装文件管理器(如果没有): `opkg install luci-app-filebrowser`
2. 在本地下载这两个脚本文件
3. 通过文件管理器上传到 `/tmp/` 目录

**方法 B: 通过终端直接创建**

在 LuCI 终端中执行:

```bash
cd /tmp
cat > passwall-diagnose.sh << 'EOF'
# 复制 passwall-diagnose.sh 的完整内容
EOF

cat > passwall-fix.sh << 'EOF'
# 复制 passwall-fix.sh 的完整内容
EOF

chmod +x passwall-diagnose.sh passwall-fix.sh
```

### 步骤 2: 运行诊断脚本

```bash
sh /tmp/passwall-diagnose.sh
```

这个脚本会收集:
- ✓ Passwall 版本和状态
- ✓ 当前节点和代理模式配置
- ✓ DNS 配置和服务状态
- ✓ 代理进程运行状态
- ✓ 透明代理规则 (nftables)
- ✓ 网络连接测试
- ✓ 日志分析
- ✓ 特定域名测试 (ChatGPT, Claude)

**输出会很长,建议:**
1. 复制全部输出保存到本地文件
2. 或者重定向到文件: `sh /tmp/passwall-diagnose.sh > /tmp/diagnostic-report.txt`
3. 然后通过 LuCI 文件管理器下载 `/tmp/diagnostic-report.txt`

### 步骤 3: 运行修复脚本

```bash
sh /tmp/passwall-fix.sh
```

这会显示交互式菜单:

```
======================================
  Passwall 快速修复工具
======================================

请选择修复选项:

1) 修复 Xray 分流模式问题
2) 修复 DNS 解析问题
3) 修复 ChatGPT/Claude 访问问题
4) 重置透明代理规则
5) 完全重启 Passwall 服务
6) 下载缺失的 GeoIP/GeoSite 数据
7) 检查并修复节点配置
8) 查看实时日志
9) 导出诊断信息
0) 退出
```

## 针对你的问题的修复步骤

### 问题 1: Xray 分流模式无法翻墙

**可能原因:**
- 缺少 GeoIP/GeoSite 数据文件
- 分流规则配置错误
- 透明代理规则未生成

**修复步骤:**

1. 首先检查是否缺少 GeoIP/GeoSite 数据:
```bash
ls -lh /usr/share/v2ray/
```

如果没有 `geoip.dat` 和 `geosite.dat`,运行修复脚本选项 **6** 下载数据文件。

2. 然后运行修复脚本选项 **1** 修复 Xray 分流模式
   - 脚本会检查文件是否存在
   - 建议切换到 `gfwlist` 模式(只代理被墙网站)
   - 自动重启服务

3. 如果还不行,运行选项 **5** 完全重启服务

### 问题 2: DNS 解析失败

**可能原因:**
- DNS 服务未正确启动
- DNS 配置错误
- DNS 查询未走代理

**修复步骤:**

1. 运行修复脚本选项 **2** 修复 DNS
2. 推荐配置:
   - **SmartDNS** (推荐): 智能分流,国内外 DNS 分开解析
   - 国内 DNS: `223.5.5.5`
   - 可信 DNS: `tcp://8.8.8.8`
3. 脚本会自动配置并重启服务
4. 测试 DNS 解析:
```bash
nslookup google.com
nslookup baidu.com
```

### 问题 3: ChatGPT/Claude 无法访问

**可能原因:**
- DNS 解析问题(先修复问题 2)
- TLS 指纹识别被检测
- 域名未加入代理规则
- 节点被封禁

**修复步骤:**

1. 先确保 DNS 正常(修复问题 2)
2. 运行修复脚本选项 **3** 修复 AI 服务访问
3. 脚本会:
   - 检查域名解析
   - 检查节点 TLS 配置
   - 建议启用 `xtls-rprx-vision` (绕过 TLS 指纹)
   - 自动添加 OpenAI 和 Anthropic 域名到代理规则
4. 重启后测试:
```bash
curl -I https://chat.openai.com
curl -I https://claude.ai
```

## 快速诊断命令

### 检查 Passwall 运行状态
```bash
/etc/init.d/passwall status
ps | grep -E "xray|sing-box|ss-|trojan"
```

### 查看实时日志
```bash
tail -f /tmp/log/passwall.log
```

### 检查 DNS 解析
```bash
nslookup google.com
nslookup chat.openai.com
nslookup claude.ai
```

### 检查透明代理规则
```bash
nft list ruleset | grep passwall
```

### 查看当前配置
```bash
uci show passwall | grep -E "enabled|tcp_node|tcp_proxy_mode|dns_mode"
```

### 测试代理连接
```bash
curl -I https://www.google.com
curl -I https://chat.openai.com
```

## 手动修复步骤

### 如果脚本无法运行,可以手动执行:

#### 1. 重启 Passwall
```bash
/etc/init.d/passwall stop
sleep 2
/etc/init.d/passwall start
```

#### 2. 切换到全局代理模式(测试用)
```bash
uci set passwall.@global[0].tcp_proxy_mode='global'
uci commit passwall
/etc/init.d/passwall restart
```

#### 3. 修复 DNS 配置
```bash
uci set passwall.@global[0].dns_mode='smartdns'
uci set passwall.@global[0].up_china_dns='223.5.5.5'
uci set passwall.@global[0].up_trust_dns='tcp://8.8.8.8'
uci commit passwall
/etc/init.d/passwall restart
```

#### 4. 添加 AI 服务域名到代理规则
```bash
echo "openai.com" >> /usr/share/passwall/rules/proxy_host
echo "anthropic.com" >> /usr/share/passwall/rules/proxy_host
/etc/init.d/passwall restart
```

#### 5. 下载 GeoIP/GeoSite 数据(使用 ghproxy)
```bash
mkdir -p /usr/share/v2ray
cd /usr/share/v2ray
wget -O geoip.dat https://ghproxy.com/https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geoip.dat
wget -O geosite.dat https://ghproxy.com/https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geosite.dat
/etc/init.d/passwall restart
```

## 导出配置供分析

如果问题仍然存在,导出完整配置:

```bash
# 运行修复脚本选项 9,或手动执行:
mkdir -p /tmp/passwall-diagnostic
uci show passwall > /tmp/passwall-diagnostic/config.txt
cp /tmp/log/passwall.log /tmp/passwall-diagnostic/
nft list ruleset > /tmp/passwall-diagnostic/nftables.txt
ps > /tmp/passwall-diagnostic/processes.txt

# 如果有 tar
cd /tmp
tar czf passwall-diagnostic.tar.gz passwall-diagnostic/
```

然后通过 LuCI 文件管理器下载 `/tmp/passwall-diagnostic.tar.gz`

## 常见错误和解决方法

### 错误: "未找到 geoip.dat/geosite.dat"
**解决:** 运行修复脚本选项 6 或手动下载(见上方)

### 错误: "DNS 解析失败"
**解决:**
1. 检查 DNS 服务是否运行: `ps | grep -E "smartdns|chinadns"`
2. 运行修复脚本选项 2
3. 尝试不同的 DNS 模式

### 错误: "代理进程未运行"
**解决:**
1. 查看日志: `tail -50 /tmp/log/passwall.log`
2. 检查节点配置: 运行修复脚本选项 7
3. 尝试全局代理模式测试节点是否有效

### 错误: "nftables 规则未生成"
**解决:** 运行修复脚本选项 4 重置透明代理规则

## 版本检查

检查当前仓库版本:
```bash
grep "PKG_VERSION" /usr/lib/opkg/info/luci-app-passwall.control
```

当前仓库版本: **25.11.15-1** (见 luci-app-passwall/Makefile:9)

如果版本过旧,考虑更新:
```bash
opkg update
opkg upgrade luci-app-passwall
```

## 需要帮助?

如果脚本运行后问题仍然存在:

1. 运行诊断脚本并保存完整输出
2. 运行修复脚本选项 9 导出诊断信息
3. 查看 `/tmp/log/passwall.log` 中的错误信息
4. 将以上信息提供给开发者或支持人员

## 注意事项

- ⚠️ 修改配置前建议备份: `uci export passwall > /tmp/passwall-backup.uci`
- ⚠️ 恢复备份: `uci import passwall < /tmp/passwall-backup.uci && uci commit passwall`
- ⚠️ 某些修复会重启服务,可能导致短暂断网
- ⚠️ 如使用 Sing-box,确保安装了 Geoview (25.3.9+ 版本要求)

## 测试清单

修复后按此清单测试:

- [ ] Passwall 服务正常运行: `/etc/init.d/passwall status`
- [ ] 代理进程正在运行: `ps | grep xray` (或其他协议)
- [ ] DNS 解析正常: `nslookup google.com`
- [ ] 可以访问 Google: `curl -I https://www.google.com`
- [ ] 可以访问 ChatGPT: `curl -I https://chat.openai.com`
- [ ] 可以访问 Claude: `curl -I https://claude.ai`
- [ ] 国内网站直连: `curl -I https://www.baidu.com`
- [ ] 透明代理规则存在: `nft list ruleset | grep passwall`

全部通过则说明配置正常!
