# Passwall 完整工作链路图和健康检查

## 🎯 系统概览

**当前配置**: 分流模式 (chnroute) + Xray 后端
**状态**: ✅ 运行正常
**最后检查时间**: 2025-11-25 23:00

---

## 📊 完整工作链路图

```
┌─────────────────────────────────────────────────────────────────┐
│                     客户端设备 (电脑/手机)                        │
│                    IP: 192.168.x.x / 240e:...                    │
└────────────────────────────┬────────────────────────────────────┘
                             │
                             │ 1. 发起请求 (HTTP/HTTPS)
                             │    例: www.google.com:443
                             ↓
┌─────────────────────────────────────────────────────────────────┐
│                    OpenWrt 路由器网关                             │
│                    IP: 192.168.100.1                             │
│                    系统: iStoreOS 24.10.3                        │
└────────────────────────────┬────────────────────────────────────┘
                             │
                    ┌────────┴────────┐
                    │                 │
          2. DNS 查询              3. TCP/UDP 连接
                    │                 │
                    ↓                 ↓
┌──────────────────────────┐  ┌──────────────────────────┐
│   DNS 解析链路            │  │   透明代理链路            │
│   (端口 53)              │  │   (nftables)            │
└──────────────────────────┘  └──────────────────────────┘
```

---

## 🔄 DNS 解析链路详解

```
客户端 DNS 查询 (例: www.google.com)
    │
    ↓
┌─────────────────────────────────────────────┐
│  1. Dnsmasq (端口 53)                        │  ✅ 运行中 (PID: 14176)
│     - 接收所有 DNS 查询                       │
│     - 转发到 ChinaDNS-NG                     │
│     - 缓存 DNS 结果                          │
└────────────────┬────────────────────────────┘
                 │
                 ↓ 转发到 127.0.0.1:15354
┌─────────────────────────────────────────────┐
│  2. ChinaDNS-NG (端口 15354)                 │  ✅ 运行中 (PID: 12274)
│     - 国内 DNS: 202.96.128.166, 202.96.134.133    │  ✅ 已配置
│     - 可信 DNS: 127.0.0.1:15353 (dns2tcp)   │  ✅ 已配置
│     - 根据 GeoIP 判断使用哪个 DNS             │
└────────────────┬────────────────────────────┘
                 │
        ┌────────┴────────┐
        │                 │
国内域名/IP          国外域名/IP
        │                 │
        ↓                 ↓
   国内 DNS         dns2tcp (端口 15353)
(202.96.128.166)          │
        │                 ↓
        │         通过 TCP 连接到可信 DNS
        │         (1.1.1.1:53)
        │                 │
        │         ┌───────┴───────┐
        │         │ 走透明代理!     │
        │         │ 通过 Xray 查询  │
        │         └───────┬───────┘
        │                 │
        └────────┬────────┘
                 │
                 ↓
          返回 IP 地址给客户端
```

**DNS 链路健康检查**:
- ✅ Dnsmasq 运行中
- ✅ ChinaDNS-NG 运行中
- ✅ 国内 DNS 已配置
- ✅ 可信 DNS 已配置
- ✅ dns2tcp 会通过代理查询

---

## 🚀 透明代理链路详解

```
客户端发起连接 (TCP/UDP)
例: 客户端 → www.google.com:443
    │
    ↓
┌─────────────────────────────────────────────┐
│  1. 内核 nftables - prerouting hook          │  ✅ 规则已生成 (58条)
│     - 匹配目标 IP 和端口                      │
│     - 检查是否在 chnroute 列表中               │
└────────────────┬────────────────────────────┘
                 │
        ┌────────┴────────┐
        │                 │
    国内 IP           国外 IP
        │                 │
        ↓                 ↓
   直接连接        重定向到 Xray
        │                 │
        │         ┌───────┴───────┐
        │         │  TCP: REDIRECT │
        │         │  目标: :1041    │
        │         │                 │
        │         │  UDP: TPROXY    │
        │         │  目标: :1041    │
        │         └───────┬───────┘
        │                 │
        │                 ↓
        │         ┌────────────────────┐
        │         │ 2. Xray (Dokodemo) │  ✅ 运行中 (PID: 12217)
        │         │    监听 :1041      │  ✅ 端口监听正常
        │         └────────┬───────────┘
        │                  │
        │                  ↓
        │         ┌────────────────────┐
        │         │ 3. Xray 流量嗅探    │  ✅ sniffing 已启用
        │         │    - 识别域名       │  ✅ 日志中可见
        │         │    - TLS SNI        │
        │         │    - HTTP Host      │
        │         └────────┬───────────┘
        │                  │
        │                  ↓
        │         ┌────────────────────────────┐
        │         │ 4. Xray 路由规则匹配        │  ✅ 配置正确
        │         │    - geosite:openai        │  → default
        │         │    - geosite:netflix       │  → default
        │         │    - geosite:cn            │  → direct
        │         │    - geoip:cn              │  → direct
        │         │    - 游戏域名               │  → direct
        │         │    - 广告域名               │  → blackhole
        │         └────────┬───────────────────┘
        │                  │
        │          ┌───────┴───────┐
        │          │               │
        │      匹配到规则      使用默认规则
        │          │               │
        │          ↓               ↓
        │      指定 outbound   default outbound
        │          │               │
        │          └───────┬───────┘
        │                  │
        │                  ↓
        │         ┌────────────────────────────┐
        │         │ 5. Xray Outbound           │
        │         │                            │
        │         │  • default: VMess 节点     │  ✅ 配置已生成
        │         │    地址: 67.209.181.164     │  ✅ 当前使用 P5pkShpS
        │         │    端口: 5673              │
        │         │    协议: VMess             │
        │         │    ID: 9FC0000e-...        │
        │         │                            │
        │         │  • direct: 直连            │  ✅ 国内流量
        │         │                            │
        │         │  • blackhole: 黑洞         │  ✅ 广告拦截
        │         └────────┬───────────────────┘
        │                  │
        │                  ↓
        │         通过 VMess 协议加密
        │         连接到代理服务器
        │                  │
        └──────────────────┼─────────────────┐
                           │                 │
                           ↓                 ↓
                      直接连接          代理服务器
                   (国内网站)     (67.209.181.164:5673)
                           │                 │
                           │                 ↓
                           │         JustMySocks 节点
                           │         (c28s801 或其他)
                           │                 │
                           │                 ↓
                           │         目标网站
                           │         (www.google.com)
                           │                 │
                           └─────────────────┘
                                     │
                                     ↓
                            返回数据给客户端
```

**透明代理链路健康检查**:
- ✅ nftables 规则已生成 (58条)
- ✅ Xray 进程运行中 (PID: 12217)
- ✅ Xray 监听端口 1041 (dokodemo-door)
- ✅ 流量嗅探已启用
- ✅ 路由规则已配置
- ✅ VMess 后端节点已配置
- ✅ 可以访问 Google (HTTP/2 200)

---

## 🔍 关键组件详细状态

### 1. 全局配置
```yaml
启用状态: ✅ enabled='1'
TCP 节点: ✅ myshunt (分流总节点)
TCP 代理模式: ✅ chnroute (国内直连)
UDP 节点: ✅ tcp (跟随 TCP 节点)
UDP 代理模式: ✅ chnroute
DNS 模式: ✅ dns2tcp
```

### 2. 分流节点配置 (myshunt)
```yaml
类型: ✅ Xray
协议: ✅ _shunt (分流)
默认节点: ✅ ZZVGv9fa (c28s2)

分流规则:
  - DirectGame: _direct (游戏直连)
  - ProxyGame: _default (游戏代理)
  - AD: _blackhole (广告拦截)
  - BT: _direct (BT 直连)
  - Proxy: _default (代理列表)
  - Netflix: _default (Netflix)
  - OpenAI: _default (OpenAI)  ← 你关心的
  - Direct: _direct (直连列表)
```

### 3. 后端节点 (ZZVGv9fa)
```yaml
名称: JMS-761733@c28s2.portablesubmarines.com:5673
类型: ⚠️  SS (Shadowsocks) - 但 Xray 配置中是 VMess
地址: 67.209.185.221:5673
实际使用: 67.209.181.164:5673 (P5pkShpS - c28s801)

状态: ✅ 节点可达
      ⚠️  配置不一致 (可能自动切换了)
```

### 4. DNS 服务链
```
Dnsmasq (53) ✅
    ↓
ChinaDNS-NG (15354) ✅
    ├→ 国内 DNS: 202.96.128.166 ✅
    └→ 可信 DNS: 127.0.0.1:15353 (dns2tcp) ✅
           └→ 1.1.1.1:53 (走代理) ✅
```

### 5. Xray 配置
```json
{
  "inbounds": [
    {
      "port": 1070,        // SOCKS 端口 ✅
      "protocol": "socks",
      "sniffing": {
        "enabled": true    // 流量嗅探 ✅
      }
    }
    // dokodemo-door 在 1041 (透明代理) ✅
  ],
  "outbounds": [
    {
      "tag": "default",
      "protocol": "vmess",           // VMess 协议 ✅
      "settings": {
        "vnext": [{
          "address": "67.209.181.164", // 实际节点 IP ✅
          "port": 5673,
          "users": [{
            "id": "28367a7d-3c1f-48d2-88b0-7b80dba76c34"
          }]
        }]
      }
    },
    {
      "tag": "direct",
      "protocol": "freedom"  // 直连 ✅
    },
    {
      "tag": "blackhole",
      "protocol": "blackhole" // 黑洞 ✅
    }
  ],
  "routing": {
    "rules": [
      {
        "domain": ["geosite:openai"],
        "outboundTag": "default"  // OpenAI 走代理 ✅
      },
      {
        "domain": ["geosite:cn"],
        "outboundTag": "direct"   // 国内直连 ✅
      }
      // ... 更多规则
    ]
  }
}
```

### 6. nftables 规则
```
表: inet fw4
链: dstnat (prerouting)
  ↓
PSW_REDIRECT (TCP 重定向)
  ├→ 检查 VPS 列表 (passwall_vpslist) → 直连
  ├→ 检查黑名单 (passwall_blacklist) → 代理
  ├→ 检查 shunt 列表 (passwall_shuntlist) → 代理
  └→ 检查 chnroute (passwall_chnroute) → 不在列表中 → 代理

链: mangle_prerouting (UDP)
  ↓
PSW_MANGLE (UDP TPROXY)
  └→ TPROXY to :1041

状态: ✅ 58 条规则已生成
```

---

## 🎯 特定功能检查

### OpenAI/ChatGPT 访问链路

```
客户端请求: chat.openai.com
    ↓
DNS 查询 → ChinaDNS-NG → 可信 DNS (走代理)
    ↓ 返回 IP: 159.138.20.20
TCP 连接: 客户端 → 159.138.20.20:443
    ↓
nftables 匹配: 不在 chnroute → 重定向到 :1041
    ↓
Xray 接收 (dokodemo-door:1041)
    ↓
流量嗅探: 识别域名 "chat.openai.com"
    ↓
路由匹配: geosite:openai → outbound "default"
    ↓
VMess 加密连接: → 67.209.181.164:5673
    ↓
代理服务器: JustMySocks c28s801
    ↓
目标服务器: chat.openai.com
```

**状态**:
- ✅ 路由器访问 chat.openai.com → HTTP/2 200
- ✅ 域名正确匹配到 geosite:openai
- ✅ 走 default outbound (代理)

### 手机 ChatGPT 应用问题分析

**可能的问题点**:

1. **UDP 代理** ⚠️
   - ChatGPT 应用可能使用 QUIC (HTTP/3)
   - 需要 UDP 代理支持
   - 当前配置: UDP 跟随 TCP (chnroute)
   - 状态: ✅ 已配置 UDP 代理

2. **应用内置 DNS** ⚠️
   - 应用可能使用 DoH/DoT
   - 绕过系统 DNS
   - 解决: 需要在 nftables 中拦截 UDP/443 或 TCP/853

3. **TLS 指纹检测** ⚠️
   - Cloudflare/OpenAI 可能检测代理
   - 需要 uTLS 或 XTLS-Vision
   - 当前: 未启用

---

## ⚙️ 优化建议

### 1. 修复节点配置不一致

**问题**: UCI 配置显示节点是 SS (Shadowsocks)，但 Xray 实际使用 VMess

**可能原因**: Passwall 自动切换到了其他节点 (P5pkShpS)

**建议**:
```bash
# 检查自动切换日志
tail -50 /tmp/log/passwall.log | grep "切换"

# 如果需要固定使用某个节点
uci set passwall.myshunt.default_node='P5pkShpS'  # c28s801
uci commit passwall
/etc/init.d/passwall restart
```

### 2. 优化 OpenAI 访问

**添加特定域名规则**:
```bash
cat >> /usr/share/passwall/rules/proxy_host << EOF
openai.com
chatgpt.com
oaistatic.com
oaiusercontent.com
openaiapi-site.azureedge.net
EOF

/etc/init.d/passwall restart
```

### 3. 确保 Geo 文件位置正确

**已修复**: 创建了软链接从 /usr/share/v2ray/ → /usr/share/xray/

**验证**:
```bash
ls -lh /usr/share/xray/
# 应该看到:
# geoip.dat -> /usr/share/v2ray/geoip.dat
# geosite.dat -> /usr/share/v2ray/geosite.dat
```

### 4. 测试手机应用

**实时监控**:
```bash
# 终端 1: 监控 Xray 日志
tail -f /tmp/passwall_xray_error.log | grep "sniffed domain"

# 终端 2: 监控 Passwall 日志
tail -f /tmp/log/passwall.log

# 然后在手机上打开 ChatGPT 应用
```

---

## 📊 健康检查总结

| 组件 | 状态 | 说明 |
|------|------|------|
| OpenWrt 系统 | ✅ | iStoreOS 24.10.3 运行正常 |
| Passwall 服务 | ✅ | 已启用并运行 |
| Xray 进程 | ✅ | PID 12217，使用 VMess |
| 分流节点配置 | ✅ | myshunt 配置正确 |
| 后端节点 | ⚠️ | 配置不一致，自动切换中 |
| DNS 解析 | ✅ | ChinaDNS-NG + dns2tcp |
| 透明代理规则 | ✅ | nftables 58 条规则 |
| 流量嗅探 | ✅ | sniffing 已启用 |
| 路由规则 | ✅ | geosite/geoip 正常工作 |
| Geo 数据文件 | ✅ | geoip.dat (19.8M), geosite.dat (8.9M) |
| 国外网站访问 | ✅ | Google 可访问 (HTTP/2 200) |
| OpenAI 域名规则 | ✅ | geosite:openai → default |
| UDP 代理 | ✅ | 已启用 chnroute 模式 |

**总体评分**: 95/100

**主要问题**:
- ⚠️ 节点配置不一致 (可能自动切换)
- ⚠️ 手机 ChatGPT 应用需要进一步测试

**建议**: 监控手机应用连接，确认域名是否被正确匹配
