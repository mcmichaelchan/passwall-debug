#!/bin/sh
# Quick script to list and switch Passwall nodes

CONFIG="passwall"

echo "========================================"
echo "  Passwall 节点列表和切换"
echo "========================================"
echo ""

# Get current node
CURRENT_TCP_NODE=$(uci -q get ${CONFIG}.@global[0].tcp_node)
echo "当前 TCP 节点: $CURRENT_TCP_NODE"
if [ -n "$CURRENT_TCP_NODE" ]; then
    CURRENT_REMARKS=$(uci -q get ${CONFIG}.${CURRENT_TCP_NODE}.remarks 2>/dev/null)
    CURRENT_TYPE=$(uci -q get ${CONFIG}.${CURRENT_TCP_NODE}.type 2>/dev/null)
    CURRENT_ADDRESS=$(uci -q get ${CONFIG}.${CURRENT_TCP_NODE}.address 2>/dev/null)
    echo "  名称: ${CURRENT_REMARKS:-未知}"
    echo "  类型: ${CURRENT_TYPE:-未知}"
    echo "  地址: ${CURRENT_ADDRESS:-空}"
fi

echo ""
echo "========================================"
echo "所有可用节点:"
echo "========================================"

# List all nodes
NODE_COUNT=0
uci show ${CONFIG} | grep "\.type=" | while read line; do
    node_id=$(echo $line | cut -d'.' -f2 | cut -d'=' -f1)
    node_type=$(echo $line | cut -d'=' -f2 | tr -d "'")

    node_remarks=$(uci -q get ${CONFIG}.${node_id}.remarks 2>/dev/null)
    node_address=$(uci -q get ${CONFIG}.${node_id}.address 2>/dev/null)
    node_port=$(uci -q get ${CONFIG}.${node_id}.port 2>/dev/null)

    # Mark current node
    if [ "$node_id" = "$CURRENT_TCP_NODE" ]; then
        marker=" ★ [当前]"
    else
        marker=""
    fi

    # Check if it's a real node (has address) or virtual node
    if [ -z "$node_address" ] || echo "$node_remarks" | grep -q "分流"; then
        node_info="[虚拟节点/分流节点]"
    else
        node_info="${node_address}:${node_port}"
    fi

    echo ""
    echo "[$node_id]${marker}"
    echo "  名称: ${node_remarks:-未命名}"
    echo "  类型: ${node_type}"
    echo "  地址: ${node_info}"

    NODE_COUNT=$((NODE_COUNT + 1))
done

echo ""
echo "========================================"
echo "总共 $NODE_COUNT 个节点"
echo "========================================"
echo ""

# Check if current node is valid
if [ -z "$CURRENT_ADDRESS" ] || echo "$CURRENT_REMARKS" | grep -q "分流"; then
    echo "⚠️  警告: 当前节点是虚拟/分流节点，无法直接使用!"
    echo ""
    echo "建议操作:"
    echo "1. 切换到一个实际节点(有IP地址的节点)"
    echo "2. 或者在分流节点中配置后端节点"
    echo ""
fi

echo "是否要切换节点? (y/n)"
read -r answer

if [ "$answer" = "y" ] || [ "$answer" = "Y" ]; then
    echo ""
    echo "请输入节点 ID (例如: 节点ID，在 [] 中显示):"
    read -r new_node_id

    # Validate node exists
    if uci -q get ${CONFIG}.${new_node_id} >/dev/null 2>&1; then
        NEW_REMARKS=$(uci -q get ${CONFIG}.${new_node_id}.remarks)
        NEW_TYPE=$(uci -q get ${CONFIG}.${new_node_id}.type)
        NEW_ADDRESS=$(uci -q get ${CONFIG}.${new_node_id}.address)

        echo ""
        echo "将切换到:"
        echo "  ID: $new_node_id"
        echo "  名称: $NEW_REMARKS"
        echo "  类型: $NEW_TYPE"
        echo "  地址: $NEW_ADDRESS"
        echo ""
        echo "确认切换? (y/n)"
        read -r confirm

        if [ "$confirm" = "y" ] || [ "$confirm" = "Y" ]; then
            uci set ${CONFIG}.@global[0].tcp_node="$new_node_id"
            uci set ${CONFIG}.@global[0].udp_node="tcp"
            uci commit ${CONFIG}
            echo "✓ 节点已切换"

            echo ""
            echo "重启 Passwall 服务..."
            /etc/init.d/passwall stop
            sleep 2
            /etc/init.d/passwall start
            sleep 5

            echo ""
            echo "验证启动状态..."
            if pgrep -f "xray|v2ray|sing-box|ss-|ssr-" >/dev/null 2>&1; then
                PROCESS_NAME=$(ps | grep -E "xray|v2ray|sing-box" | grep -v grep | awk '{print $5}' | head -1)
                echo "✓ 代理进程已启动: $PROCESS_NAME"

                # Check nftables
                if nft list ruleset 2>/dev/null | grep -q "passwall"; then
                    echo "✓ nftables 规则已生成"

                    echo ""
                    echo "测试网络连接..."
                    sleep 2
                    if timeout 5 curl -I -s https://www.google.com >/dev/null 2>&1; then
                        echo "✓ 可以访问 Google - 代理工作正常!"
                    else
                        echo "⚠️  无法访问 Google - 可能需要等待或检查节点"
                    fi
                else
                    echo "⚠️  nftables 规则未生成"
                fi
            else
                echo "✗ 代理进程未启动"
                echo ""
                echo "查看最近日志:"
                tail -20 /tmp/log/${CONFIG}.log
            fi
        else
            echo "已取消"
        fi
    else
        echo "✗ 节点 ID '$new_node_id' 不存在"
    fi
else
    echo "未切换节点"
fi

echo ""
echo "完成"
