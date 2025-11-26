#!/bin/sh
# 修复节点连接问题

CONFIG="passwall"

echo "========================================"
echo "  修复节点连接问题"
echo "========================================"
echo ""

# 获取当前分流节点配置
TCP_NODE=$(uci -q get ${CONFIG}.@global[0].tcp_node)
DEFAULT_NODE=$(uci -q get ${CONFIG}.${TCP_NODE}.default_node)

echo "当前分流节点的默认后端节点:"
if [ -n "$DEFAULT_NODE" ]; then
    DEFAULT_REMARKS=$(uci -q get ${CONFIG}.${DEFAULT_NODE}.remarks)
    DEFAULT_ADDRESS=$(uci -q get ${CONFIG}.${DEFAULT_NODE}.address)
    DEFAULT_PORT=$(uci -q get ${CONFIG}.${DEFAULT_NODE}.port)
    echo "  名称: $DEFAULT_REMARKS"
    echo "  地址: $DEFAULT_ADDRESS:$DEFAULT_PORT"
else
    echo "  未配置"
fi

echo ""
echo "==> 测试所有可用节点..."
echo ""

# 找出所有实际节点并测试
WORKING_NODES=""
uci show ${CONFIG} | grep "\.type=" | grep -v "\.${TCP_NODE}\." | while read line; do
    node_id=$(echo $line | cut -d'.' -f2 | cut -d'=' -f1)
    node_type=$(uci -q get ${CONFIG}.${node_id}.type)
    node_address=$(uci -q get ${CONFIG}.${node_id}.address)
    node_port=$(uci -q get ${CONFIG}.${node_id}.port)
    node_remarks=$(uci -q get ${CONFIG}.${node_id}.remarks)

    # 只测试真实节点（有地址的）
    if [ -n "$node_address" ] && [ "$node_address" != "nil" ]; then
        echo "测试节点: $node_remarks ($node_id)"
        echo "  地址: $node_address:$node_port"

        # Ping 测试
        if ping -c 1 -W 2 "$node_address" >/dev/null 2>&1; then
            echo "  ✓ IP 可达"

            # 端口测试
            if command -v nc >/dev/null 2>&1; then
                if nc -zw3 "$node_address" "$node_port" 2>/dev/null; then
                    echo "  ✓ 端口 $node_port 可连接"
                    echo "  >>> 这个节点可用!"
                    echo "$node_id|$node_remarks" >> /tmp/working_nodes.txt
                else
                    echo "  ✗ 端口 $node_port 无法连接"
                fi
            fi
        else
            echo "  ✗ IP 不可达"
        fi
        echo ""
    fi
done

# 读取可用节点
if [ -f "/tmp/working_nodes.txt" ]; then
    echo "========================================"
    echo "找到以下可用节点:"
    echo "========================================"

    cat /tmp/working_nodes.txt | while IFS='|' read node_id node_remarks; do
        echo "  [$node_id] $node_remarks"
    done

    echo ""
    echo "是否要切换到第一个可用节点? (y/n)"
    read -r answer

    if [ "$answer" = "y" ] || [ "$answer" = "Y" ]; then
        # 获取第一个可用节点
        FIRST_NODE=$(head -1 /tmp/working_nodes.txt | cut -d'|' -f1)
        FIRST_REMARKS=$(head -1 /tmp/working_nodes.txt | cut -d'|' -f2)

        echo ""
        echo "切换默认节点到: $FIRST_REMARKS"

        # 更新分流节点的默认后端
        uci set ${CONFIG}.${TCP_NODE}.default_node="$FIRST_NODE"
        uci set ${CONFIG}.${TCP_NODE}.main_node="$FIRST_NODE"
        uci commit ${CONFIG}

        echo "✓ 配置已更新"

        echo ""
        echo "重启 Passwall 服务..."
        /etc/init.d/passwall restart
        sleep 5

        echo ""
        echo "验证..."
        if pgrep xray >/dev/null 2>&1; then
            echo "✓ Xray 运行中"

            echo ""
            echo "等待 5 秒后测试连接..."
            sleep 5

            # 测试 Google
            echo "测试访问 Google..."
            if curl -I -s -m 10 https://www.google.com 2>&1 | grep -q "HTTP"; then
                echo "✓✓✓ 成功! 可以访问 Google!"
            else
                echo "⚠️  仍然无法访问 Google"
                echo "   可能需要更多时间，或者尝试其他节点"
            fi

            # 测试 ChatGPT
            echo ""
            echo "测试访问 ChatGPT..."
            if curl -I -s -m 10 https://chat.openai.com 2>&1 | grep -q "HTTP"; then
                echo "✓ 可以访问 ChatGPT"
            else
                echo "⚠️  无法访问 ChatGPT"
            fi
        else
            echo "✗ Xray 未运行"
        fi
    else
        echo "已取消"
    fi

    rm -f /tmp/working_nodes.txt
else
    echo "========================================"
    echo "✗ 没有找到可用的节点!"
    echo "========================================"
    echo ""
    echo "可能的原因:"
    echo "1. 所有节点都无法连接（节点失效）"
    echo "2. 网络问题导致无法连接到代理服务器"
    echo "3. 节点订阅过期"
    echo ""
    echo "建议:"
    echo "1. 更新节点订阅:"
    echo "   在 LuCI: 服务 -> PassWall -> 节点订阅 -> 更新订阅"
    echo ""
    echo "2. 手动添加可用节点:"
    echo "   服务 -> PassWall -> 节点列表 -> 添加"
    echo ""
    echo "3. 检查订阅地址是否有效:"
    echo "   你的订阅: justmysocks"
    echo "   订阅可能需要在官网刷新或续费"
    echo ""
    echo "4. 临时解决方案 - 使用公共节点测试:"
    echo "   在网上找一些免费的 VMess/Trojan 节点进行测试"
    echo ""
fi

echo ""
echo "完成"
