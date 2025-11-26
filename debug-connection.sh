#!/bin/sh
# 深度调试 Passwall 连接问题

CONFIG="passwall"

echo "========================================"
echo "  Passwall 连接问题深度调试"
echo "========================================"
echo ""

# 检查 Xray 配置文件内容
echo "==> [1/5] 检查 Xray 实际配置..."
XRAY_CONFIG="/tmp/etc/passwall/TCP_UDP_SOCKS.json"

if [ -f "$XRAY_CONFIG" ]; then
    echo "✓ 找到配置文件: $XRAY_CONFIG"
    echo ""
    echo "配置文件大小: $(du -h $XRAY_CONFIG | awk '{print $1}')"
    echo ""

    if command -v jq >/dev/null 2>&1; then
        echo "配置结构:"
        echo "  Inbounds: $(jq -r '.inbounds | length' $XRAY_CONFIG 2>/dev/null)"
        echo "  Outbounds: $(jq -r '.outbounds | length' $XRAY_CONFIG 2>/dev/null)"
        echo ""

        echo "Outbounds 列表:"
        jq -r '.outbounds[] | "  - \(.tag) (\(.protocol))"' $XRAY_CONFIG 2>/dev/null | head -20

        echo ""
        echo "Routing 规则数量: $(jq -r '.routing.rules | length' $XRAY_CONFIG 2>/dev/null)"
    else
        echo "配置文件前 100 行:"
        head -100 "$XRAY_CONFIG"
    fi
else
    echo "✗ 配置文件不存在: $XRAY_CONFIG"
fi

# 检查 Xray 进程详情
echo ""
echo "==> [2/5] 检查 Xray 进程状态..."
if pgrep xray >/dev/null 2>&1; then
    XRAY_PID=$(pgrep xray)
    echo "✓ Xray PID: $XRAY_PID"

    # 显示完整命令行
    echo ""
    echo "完整命令行:"
    ps | grep "$XRAY_PID" | grep -v grep

    # 检查监听端口
    echo ""
    echo "Xray 监听的端口:"
    netstat -tlnp 2>/dev/null | grep "$XRAY_PID"
else
    echo "✗ Xray 未运行"
fi

# 检查节点连接性
echo ""
echo "==> [3/5] 检查后端节点连接性..."
TCP_NODE=$(uci -q get ${CONFIG}.@global[0].tcp_node)
DEFAULT_NODE=$(uci -q get ${CONFIG}.${TCP_NODE}.default_node)

if [ -n "$DEFAULT_NODE" ] && [ "$DEFAULT_NODE" != "_direct" ]; then
    NODE_ADDRESS=$(uci -q get ${CONFIG}.${DEFAULT_NODE}.address)
    NODE_PORT=$(uci -q get ${CONFIG}.${DEFAULT_NODE}.port)
    NODE_REMARKS=$(uci -q get ${CONFIG}.${DEFAULT_NODE}.remarks)

    echo "后端节点: $NODE_REMARKS"
    echo "  地址: $NODE_ADDRESS:$NODE_PORT"
    echo ""

    # Ping 测试
    echo "测试节点可达性..."
    if ping -c 2 -W 2 "$NODE_ADDRESS" >/dev/null 2>&1; then
        echo "✓ 节点 IP 可达"
    else
        echo "⚠️  节点 IP 不可达 (ICMP 可能被禁用)"
    fi

    # 端口测试
    if command -v nc >/dev/null 2>&1; then
        echo "测试节点端口..."
        if timeout 3 nc -zw2 "$NODE_ADDRESS" "$NODE_PORT" 2>/dev/null; then
            echo "✓ 节点端口 $NODE_PORT 可连接"
        else
            echo "✗ 节点端口 $NODE_PORT 无法连接"
        fi
    fi
fi

# 检查透明代理规则
echo ""
echo "==> [4/5] 检查透明代理规则..."
echo "nftables Passwall 相关链:"
nft list ruleset 2>/dev/null | grep -E "chain (passwall|dstnat|mangle)" | head -20

echo ""
echo "检查是否有流量转发规则..."
if nft list ruleset 2>/dev/null | grep -q "redirect"; then
    echo "✓ 找到 redirect 规则"
    nft list ruleset 2>/dev/null | grep "redirect" | head -5
else
    echo "⚠️  未找到 redirect 规则"
fi

if nft list ruleset 2>/dev/null | grep -q "tproxy"; then
    echo "✓ 找到 tproxy 规则"
    nft list ruleset 2>/dev/null | grep "tproxy" | head -5
else
    echo "⚠️  未找到 tproxy 规则"
fi

# 测试实际代理连接
echo ""
echo "==> [5/5] 测试实际连接..."

echo "1. 测试路由器本身能否翻墙:"
if timeout 10 curl -I -s https://www.google.com 2>&1 | head -1; then
    echo "✓ 路由器可以访问 Google"
else
    echo "✗ 路由器无法访问 Google"
fi

echo ""
echo "2. 测试通过 SOCKS 代理:"
# 查找 SOCKS 端口
SOCKS_PORT=$(netstat -tlnp 2>/dev/null | grep xray | grep "127.0.0.1:1" | head -1 | awk '{print $4}' | cut -d':' -f2)
if [ -n "$SOCKS_PORT" ]; then
    echo "找到 SOCKS 端口: $SOCKS_PORT"
    if timeout 10 curl -x socks5://127.0.0.1:$SOCKS_PORT -I -s https://www.google.com 2>&1 | head -1; then
        echo "✓ SOCKS 代理可用"
    else
        echo "✗ SOCKS 代理不可用"
    fi
else
    echo "⚠️  未找到 SOCKS 端口"
fi

echo ""
echo "3. 测试 DNS over HTTPS (DoH):"
if timeout 5 curl -H "accept: application/dns-json" "https://1.1.1.1/dns-query?name=google.com" 2>/dev/null | grep -q "Answer"; then
    echo "✓ DoH 可用"
else
    echo "⚠️  DoH 不可用"
fi

echo ""
echo "4. 使用 tcping 测试目标网站:"
for host in www.google.com chat.openai.com claude.ai; do
    if command -v tcping >/dev/null 2>&1; then
        result=$(tcping -q -c 1 -t 3 $host 443 2>&1)
        if echo "$result" | grep -q "succeed"; then
            echo "✓ $host:443 可达"
        else
            echo "✗ $host:443 不可达"
        fi
    else
        echo "⚠️  tcping 未安装，跳过"
        break
    fi
done

# 检查最近的日志
echo ""
echo "==> 最近的 Passwall 日志 (最后 30 行)..."
tail -30 /tmp/log/passwall.log

echo ""
echo "========================================"
echo "  可能的问题和解决方案"
echo "========================================"
echo ""

# 分析问题
HAS_ISSUE=0

# 检查节点是否可连接
if [ -n "$NODE_ADDRESS" ]; then
    if ! timeout 3 nc -zw2 "$NODE_ADDRESS" "$NODE_PORT" 2>/dev/null; then
        echo "⚠️  问题 1: 后端节点无法连接"
        echo "   解决方案:"
        echo "   - 检查节点配置是否正确"
        echo "   - 在 LuCI 界面测试节点连接"
        echo "   - 尝试切换到其他节点"
        echo "   - 检查节点订阅是否过期"
        echo ""
        HAS_ISSUE=1
    fi
fi

# 检查分流规则是否生效
if ! curl -I -s -m 5 https://www.google.com >/dev/null 2>&1; then
    echo "⚠️  问题 2: 无法访问国外网站"
    echo "   可能原因:"
    echo "   - 分流规则将 Google 判断为直连"
    echo "   - 透明代理规则未生效"
    echo "   - 节点本身有问题"
    echo ""
    echo "   临时解决方案 - 切换到全局代理模式测试:"
    echo "   uci set passwall.@global[0].tcp_proxy_mode='global'"
    echo "   uci commit passwall"
    echo "   /etc/init.d/passwall restart"
    echo ""
    HAS_ISSUE=1
fi

if [ "$HAS_ISSUE" -eq 0 ]; then
    echo "✓ 未发现明显问题"
    echo ""
    echo "如果仍然无法访问某些网站，可能需要:"
    echo "1. 等待更长时间让连接建立"
    echo "2. 在分流规则中添加特定域名"
    echo "3. 检查客户端设备的网关和 DNS 设置"
fi

echo ""
echo "调试完成"
echo ""
echo "导出详细信息供分析:"
echo "  uci show passwall > /tmp/passwall-full-config.txt"
echo "  cat $XRAY_CONFIG > /tmp/xray-config.json"
echo ""
