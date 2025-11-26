#!/bin/sh
# Fix Passwall Node Configuration Issue
# The problem: No proxy process is running because TCP node is a "shunt node" with no backend

CONFIG="passwall"

echo "========================================"
echo "  修复 Passwall 节点配置问题"
echo "========================================"
echo ""
echo "检测到的问题:"
echo "1. ✗ 没有任何代理进程在运行"
echo "2. ✗ 当前节点是 '分流总节点' (虚拟节点)"
echo "3. ✗ 节点地址为空"
echo "4. ✗ nftables 规则未生成"
echo ""
echo "原因: '分流总节点' 是用于负载均衡的虚拟节点,"
echo "      它需要配置实际的后端节点才能工作。"
echo ""

# Step 1: List all available nodes
echo "==> [1/3] 检查可用的节点..."
echo ""
echo "你的节点列表:"
uci show ${CONFIG} | grep "\.remarks=" | while read line; do
    node_id=$(echo $line | cut -d'.' -f2)
    node_type=$(uci -q get ${CONFIG}.${node_id}.type)
    node_remarks=$(uci -q get ${CONFIG}.${node_id}.remarks)
    node_address=$(uci -q get ${CONFIG}.${node_id}.address)
    node_port=$(uci -q get ${CONFIG}.${node_id}.port)

    if [ "$node_type" != "Xray" ] || [ -n "$node_address" ]; then
        echo "  [$node_id] $node_remarks ($node_type) - ${node_address}:${node_port}"
    fi
done

echo ""
echo "当前配置的节点:"
TCP_NODE=$(uci -q get ${CONFIG}.@global[0].tcp_node)
echo "  TCP节点ID: $TCP_NODE"
if [ -n "$TCP_NODE" ]; then
    NODE_TYPE=$(uci -q get ${CONFIG}.${TCP_NODE}.type)
    NODE_REMARKS=$(uci -q get ${CONFIG}.${TCP_NODE}.remarks)
    echo "  节点名称: $NODE_REMARKS"
    echo "  节点类型: $NODE_TYPE"
fi

echo ""
echo "==> [2/3] 分析问题..."

# Check if it's a shunt node
if [ "$NODE_REMARKS" = "分流总节点" ] || echo "$NODE_REMARKS" | grep -q "分流"; then
    echo "✗ 检测到当前节点是分流节点"
    echo ""
    echo "分流节点需要配置后端节点才能工作。"
    echo "请选择一个实际的节点作为 TCP 主节点。"
    echo ""

    # Find first available real node
    echo "查找可用的实际节点..."
    REAL_NODE=$(uci show ${CONFIG} | grep "\.type=" | grep -v "Xray.*分流" | head -1 | cut -d'.' -f2 | cut -d'=' -f1)

    if [ -n "$REAL_NODE" ]; then
        REAL_NODE_REMARKS=$(uci -q get ${CONFIG}.${REAL_NODE}.remarks)
        REAL_NODE_TYPE=$(uci -q get ${CONFIG}.${REAL_NODE}.type)
        REAL_NODE_ADDRESS=$(uci -q get ${CONFIG}.${REAL_NODE}.address)

        echo ""
        echo "找到可用节点:"
        echo "  ID: $REAL_NODE"
        echo "  名称: $REAL_NODE_REMARKS"
        echo "  类型: $REAL_NODE_TYPE"
        echo "  地址: $REAL_NODE_ADDRESS"
        echo ""
        echo "是否切换到这个节点? (y/n)"
        read -r answer

        if [ "$answer" = "y" ] || [ "$answer" = "Y" ]; then
            echo ""
            echo "==> [3/3] 切换节点..."
            uci set ${CONFIG}.@global[0].tcp_node="$REAL_NODE"
            uci set ${CONFIG}.@global[0].udp_node="tcp"
            uci commit ${CONFIG}
            echo "✓ 已切换到节点: $REAL_NODE_REMARKS"

            echo ""
            echo "重启 Passwall 服务..."
            /etc/init.d/passwall restart
            sleep 5

            echo ""
            echo "验证节点启动..."
            if pgrep -f "xray|v2ray|sing-box|ss-|ssr-" >/dev/null 2>&1; then
                PROCESS=$(ps | grep -E "xray|v2ray|sing-box" | grep -v grep | head -1)
                echo "✓ 代理进程已启动:"
                echo "  $PROCESS"
            else
                echo "✗ 代理进程未启动"
                echo ""
                echo "查看错误日志:"
                tail -20 /tmp/log/${CONFIG}.log | grep -i "error\|fail\|错误\|失败"
            fi

            echo ""
            echo "检查 nftables 规则..."
            if nft list ruleset 2>/dev/null | grep -q "passwall"; then
                echo "✓ nftables 规则已生成"
            else
                echo "✗ nftables 规则未生成"
            fi
        else
            echo "已取消"
        fi
    else
        echo "✗ 未找到可用的实际节点"
        echo ""
        echo "请在 LuCI 界面添加节点:"
        echo "  服务 -> PassWall -> 节点列表 -> 添加"
    fi
else
    echo "当前节点不是分流节点，检查其他问题..."
    echo ""

    # Check if node has valid address
    NODE_ADDRESS=$(uci -q get ${CONFIG}.${TCP_NODE}.address)
    if [ -z "$NODE_ADDRESS" ]; then
        echo "✗ 节点地址为空"
        echo ""
        echo "请检查节点配置或选择其他节点。"
    else
        echo "节点地址: $NODE_ADDRESS"
        echo ""
        echo "节点配置看起来正常，但进程未启动。"
        echo "可能的原因:"
        echo "1. 节点服务器不可达"
        echo "2. 节点配置错误"
        echo "3. 代理程序未安装"
        echo ""
        echo "是否尝试重启服务? (y/n)"
        read -r answer

        if [ "$answer" = "y" ] || [ "$answer" = "Y" ]; then
            echo ""
            /etc/init.d/passwall restart
            sleep 5

            if pgrep -f "xray|v2ray|sing-box|ss-|ssr-" >/dev/null 2>&1; then
                echo "✓ 代理进程已启动"
            else
                echo "✗ 代理进程仍未启动，查看日志:"
                tail -30 /tmp/log/${CONFIG}.log
            fi
        fi
    fi
fi

echo ""
echo "========================================"
echo "  完成"
echo "========================================"
echo ""
echo "如需手动配置:"
echo "1. 在 LuCI 界面查看节点列表:"
echo "   服务 -> PassWall -> 节点列表"
echo ""
echo "2. 在基本设置中选择正确的节点:"
echo "   服务 -> PassWall -> 基本设置 -> TCP 主节点"
echo ""
echo "3. 确保选择的不是 '分流总节点' 或其他虚拟节点"
echo ""
echo "4. 如果节点确实需要分流功能，需要:"
echo "   - 在 '分流总节点' 中配置实际的后端节点"
echo "   - 或者先切换到单个实际节点测试"
echo ""
