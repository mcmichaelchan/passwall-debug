#!/bin/sh
# Passwall Xray 分流节点 - 一键诊断和修复脚本
# 专门用于解决"分流总节点"无法启动的问题

CONFIG="passwall"

echo "========================================"
echo "  Passwall Xray 分流节点修复工具"
echo "========================================"
echo ""
echo "此脚本将："
echo "1. 检查 xray-core 安装状态"
echo "2. 检查分流规则和后端节点配置"
echo "3. 检查 Geo 数据文件"
echo "4. 修复所有发现的问题"
echo "5. 重启服务并验证"
echo ""
echo "按 Enter 开始..."
read

# ============================================
# 第一步：检查 xray-core 安装
# ============================================
echo ""
echo "==> [1/6] 检查 xray-core 安装状态..."

if command -v xray >/dev/null 2>&1; then
    XRAY_VERSION=$(xray version 2>/dev/null | head -1)
    echo "✓ xray-core 已安装: $XRAY_VERSION"

    # 检查版本
    XRAY_VER_NUM=$(echo "$XRAY_VERSION" | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1)
    echo "  版本号: $XRAY_VER_NUM"
else
    echo "✗ xray-core 未安装！"
    echo ""
    echo "分流节点必须安装 xray-core 才能工作。"
    echo ""
    echo "是否现在安装 xray-core? (y/n)"
    read -r answer

    if [ "$answer" = "y" ] || [ "$answer" = "Y" ]; then
        echo "更新软件包列表..."
        opkg update

        echo "安装 xray-core..."
        opkg install xray-core

        if command -v xray >/dev/null 2>&1; then
            echo "✓ xray-core 安装成功"
            XRAY_VERSION=$(xray version 2>/dev/null | head -1)
            echo "  版本: $XRAY_VERSION"
        else
            echo "✗ xray-core 安装失败"
            echo "请手动安装: opkg install xray-core"
            exit 1
        fi
    else
        echo "已取消。分流节点无法工作。"
        exit 1
    fi
fi

# ============================================
# 第二步：检查当前节点配置
# ============================================
echo ""
echo "==> [2/6] 检查当前节点配置..."

TCP_NODE=$(uci -q get ${CONFIG}.@global[0].tcp_node)
echo "TCP 节点 ID: $TCP_NODE"

if [ -z "$TCP_NODE" ]; then
    echo "✗ 未配置 TCP 节点"
    exit 1
fi

NODE_TYPE=$(uci -q get ${CONFIG}.${TCP_NODE}.type)
NODE_PROTOCOL=$(uci -q get ${CONFIG}.${TCP_NODE}.protocol)
NODE_REMARKS=$(uci -q get ${CONFIG}.${TCP_NODE}.remarks)

echo "节点信息:"
echo "  名称: $NODE_REMARKS"
echo "  类型: $NODE_TYPE"
echo "  协议: $NODE_PROTOCOL"

if [ "$NODE_TYPE" != "Xray" ]; then
    echo "✗ 当前节点类型不是 Xray: $NODE_TYPE"
    echo "  分流功能需要 Xray 类型节点"
    exit 1
fi

if [ "$NODE_PROTOCOL" != "_shunt" ]; then
    echo "⚠️  当前节点不是分流节点: $NODE_PROTOCOL"
    echo "  如果你想使用分流功能，协议应该是 _shunt"
else
    echo "✓ 当前节点是分流节点"
fi

# ============================================
# 第三步：检查分流规则配置
# ============================================
echo ""
echo "==> [3/6] 检查分流规则配置..."

if [ "$NODE_PROTOCOL" = "_shunt" ]; then
    # 检查各个分流规则配置
    echo "检查分流规则设置:"

    # 默认节点
    DEFAULT_NODE=$(uci -q get ${CONFIG}.${TCP_NODE}.default_node)
    if [ -n "$DEFAULT_NODE" ] && [ "$DEFAULT_NODE" != "_direct" ] && [ "$DEFAULT_NODE" != "_blackhole" ]; then
        DEFAULT_REMARKS=$(uci -q get ${CONFIG}.${DEFAULT_NODE}.remarks 2>/dev/null)
        echo "  默认节点: ${DEFAULT_REMARKS:-$DEFAULT_NODE}"
    else
        echo "  默认节点: ${DEFAULT_NODE:-未设置}"
    fi

    # 主要分流规则
    for rule in main youtube netflix openai anthropic; do
        rule_node=$(uci -q get ${CONFIG}.${TCP_NODE}.${rule}_node 2>/dev/null)
        if [ -n "$rule_node" ]; then
            if [ "$rule_node" = "_direct" ] || [ "$rule_node" = "_blackhole" ] || [ "$rule_node" = "_default" ]; then
                echo "  ${rule}: ${rule_node}"
            else
                rule_remarks=$(uci -q get ${CONFIG}.${rule_node}.remarks 2>/dev/null)
                echo "  ${rule}: ${rule_remarks:-$rule_node}"
            fi
        fi
    done

    # 检查是否有后端节点配置
    if [ -z "$DEFAULT_NODE" ] || [ "$DEFAULT_NODE" = "nil" ]; then
        echo ""
        echo "✗ 警告: 默认节点未配置！"
        echo "  分流节点需要至少配置一个默认后端节点。"
        echo ""
        echo "可用的节点列表:"
        uci show ${CONFIG} | grep "\.type=" | grep -v "${TCP_NODE}" | while read line; do
            nid=$(echo $line | cut -d'.' -f2 | cut -d'=' -f1)
            ntype=$(uci -q get ${CONFIG}.${nid}.type)
            nremarks=$(uci -q get ${CONFIG}.${nid}.remarks)
            naddress=$(uci -q get ${CONFIG}.${nid}.address)
            if [ -n "$naddress" ]; then
                echo "  [$nid] $nremarks ($ntype) - $naddress"
            fi
        done

        echo ""
        echo "是否要配置默认节点? (y/n)"
        read -r answer

        if [ "$answer" = "y" ] || [ "$answer" = "Y" ]; then
            echo "请输入要使用的节点 ID (例如: @nodes[0]):"
            read -r backend_node

            if uci -q get ${CONFIG}.${backend_node} >/dev/null 2>&1; then
                uci set ${CONFIG}.${TCP_NODE}.default_node="$backend_node"
                uci set ${CONFIG}.${TCP_NODE}.main_node="$backend_node"
                uci commit ${CONFIG}
                echo "✓ 已设置默认节点: $backend_node"
            else
                echo "✗ 节点不存在: $backend_node"
            fi
        fi
    else
        echo "✓ 默认节点已配置"
    fi
fi

# ============================================
# 第四步：检查 Geo 数据文件
# ============================================
echo ""
echo "==> [4/6] 检查 Geo 数据文件..."

# 检查多个可能的位置
GEO_PATHS="/usr/share/xray /usr/share/v2ray /usr/share/passwall"
GEOIP_FOUND=""
GEOSITE_FOUND=""

for path in $GEO_PATHS; do
    if [ -f "$path/geoip.dat" ] && [ -s "$path/geoip.dat" ]; then
        GEOIP_SIZE=$(du -h $path/geoip.dat | awk '{print $1}')
        echo "✓ geoip.dat 找到: $path/geoip.dat ($GEOIP_SIZE)"
        GEOIP_FOUND="$path/geoip.dat"
        break
    fi
done

for path in $GEO_PATHS; do
    if [ -f "$path/geosite.dat" ] && [ -s "$path/geosite.dat" ]; then
        GEOSITE_SIZE=$(du -h $path/geosite.dat | awk '{print $1}')
        # 检查是否太小 (正常应该是几MB)
        SIZE_KB=$(du -k $path/geosite.dat | awk '{print $1}')
        if [ "$SIZE_KB" -lt 100 ]; then
            echo "⚠️  geosite.dat 文件太小: $path/geosite.dat ($GEOSITE_SIZE)"
            echo "    正常大小应该是几MB，可能下载未完成"
        else
            echo "✓ geosite.dat 找到: $path/geosite.dat ($GEOSITE_SIZE)"
            GEOSITE_FOUND="$path/geosite.dat"
        fi
        break
    fi
done

# 如果缺少文件，提供下载
NEED_DOWNLOAD=""

if [ -z "$GEOIP_FOUND" ]; then
    echo "✗ geoip.dat 未找到"
    NEED_DOWNLOAD="yes"
fi

if [ -z "$GEOSITE_FOUND" ]; then
    echo "✗ geosite.dat 未找到"
    NEED_DOWNLOAD="yes"
else
    # 检查 geosite.dat 大小
    SIZE_KB=$(du -k $GEOSITE_FOUND | awk '{print $1}')
    if [ "$SIZE_KB" -lt 100 ]; then
        echo "✗ geosite.dat 文件损坏或不完整"
        NEED_DOWNLOAD="yes"
    fi
fi

if [ -n "$NEED_DOWNLOAD" ]; then
    echo ""
    echo "分流功能需要 Geo 数据文件才能正常工作。"
    echo "是否现在下载? (y/n)"
    read -r answer

    if [ "$answer" = "y" ] || [ "$answer" = "Y" ]; then
        # 优先使用 /usr/share/xray
        mkdir -p /usr/share/xray
        cd /usr/share/xray

        echo ""
        echo "选择下载源:"
        echo "1) GitHub 官方 (可能较慢)"
        echo "2) ghproxy 镜像 (推荐)"
        echo "3) jsDelivr CDN"
        read -r source

        case "$source" in
            1)
                GEOIP_URL="https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geoip.dat"
                GEOSITE_URL="https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geosite.dat"
                ;;
            2)
                GEOIP_URL="https://ghproxy.com/https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geoip.dat"
                GEOSITE_URL="https://ghproxy.com/https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geosite.dat"
                ;;
            3)
                GEOIP_URL="https://cdn.jsdelivr.net/gh/Loyalsoldier/v2ray-rules-dat@release/geoip.dat"
                GEOSITE_URL="https://cdn.jsdelivr.net/gh/Loyalsoldier/v2ray-rules-dat@release/geosite.dat"
                ;;
            *)
                GEOIP_URL="https://ghproxy.com/https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geoip.dat"
                GEOSITE_URL="https://ghproxy.com/https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geosite.dat"
                ;;
        esac

        if [ -z "$GEOIP_FOUND" ]; then
            echo ""
            echo "下载 geoip.dat..."
            if command -v wget >/dev/null 2>&1; then
                wget -O geoip.dat "$GEOIP_URL"
            else
                curl -L -o geoip.dat "$GEOIP_URL"
            fi

            if [ -f "geoip.dat" ] && [ -s "geoip.dat" ]; then
                SIZE=$(du -h geoip.dat | awk '{print $1}')
                echo "✓ geoip.dat 下载成功 ($SIZE)"
            else
                echo "✗ geoip.dat 下载失败"
            fi
        fi

        echo ""
        echo "下载 geosite.dat (可能需要几分钟)..."
        rm -f geosite.dat 2>/dev/null
        if command -v wget >/dev/null 2>&1; then
            wget -O geosite.dat "$GEOSITE_URL"
        else
            curl -L -o geosite.dat "$GEOSITE_URL"
        fi

        if [ -f "geosite.dat" ] && [ -s "geosite.dat" ]; then
            SIZE=$(du -h geosite.dat | awk '{print $1}')
            SIZE_KB=$(du -k geosite.dat | awk '{print $1}')
            if [ "$SIZE_KB" -gt 100 ]; then
                echo "✓ geosite.dat 下载成功 ($SIZE)"
            else
                echo "✗ geosite.dat 下载失败或不完整 ($SIZE)"
            fi
        else
            echo "✗ geosite.dat 下载失败"
        fi

        # 同时复制到 /usr/share/v2ray
        mkdir -p /usr/share/v2ray
        cp -f geoip.dat /usr/share/v2ray/ 2>/dev/null
        cp -f geosite.dat /usr/share/v2ray/ 2>/dev/null
    fi
fi

# ============================================
# 第五步：检查 Xray 配置文件
# ============================================
echo ""
echo "==> [5/6] 检查 Xray 配置文件..."

XRAY_CONFIG="/tmp/etc/${CONFIG}/xray/config.json"

if [ -f "$XRAY_CONFIG" ]; then
    CONFIG_SIZE=$(du -h $XRAY_CONFIG | awk '{print $1}')
    echo "✓ Xray 配置文件存在: $XRAY_CONFIG ($CONFIG_SIZE)"

    # 检查配置是否有效
    if command -v xray >/dev/null 2>&1; then
        echo "验证配置文件..."
        if xray test -c "$XRAY_CONFIG" 2>/dev/null; then
            echo "✓ 配置文件语法正确"
        else
            echo "✗ 配置文件语法错误:"
            xray test -c "$XRAY_CONFIG" 2>&1 | head -10
        fi
    fi

    # 显示配置概要
    echo ""
    echo "配置概要:"
    if command -v jq >/dev/null 2>&1; then
        echo "  Inbounds: $(jq -r '.inbounds | length' $XRAY_CONFIG 2>/dev/null)"
        echo "  Outbounds: $(jq -r '.outbounds | length' $XRAY_CONFIG 2>/dev/null)"
        echo "  Routing rules: $(jq -r '.routing.rules | length' $XRAY_CONFIG 2>/dev/null)"
    else
        grep -o '"tag"' $XRAY_CONFIG | wc -l | xargs echo "  Tags: "
    fi
else
    echo "✗ Xray 配置文件不存在"
    echo "  这意味着 Passwall 还未生成 Xray 配置"
fi

# ============================================
# 第六步：重启服务并验证
# ============================================
echo ""
echo "==> [6/6] 重启服务并验证..."

echo "准备重启 Passwall 服务..."
echo "是否继续? (y/n)"
read -r answer

if [ "$answer" = "y" ] || [ "$answer" = "Y" ]; then
    echo ""
    echo "停止服务..."
    /etc/init.d/passwall stop
    sleep 2

    echo "清理临时文件..."
    rm -rf /tmp/etc/${CONFIG}/*
    rm -rf /var/lock/${CONFIG}*.lock

    echo "启动服务..."
    /etc/init.d/passwall start
    sleep 5

    echo ""
    echo "验证启动状态..."

    # 检查 Xray 进程
    if pgrep xray >/dev/null 2>&1; then
        XRAY_PID=$(pgrep xray)
        echo "✓ Xray 进程运行中 (PID: $XRAY_PID)"

        # 显示进程信息
        ps | grep "$XRAY_PID" | grep -v grep
    else
        echo "✗ Xray 进程未运行"
        echo ""
        echo "查看最近日志:"
        tail -30 /tmp/log/${CONFIG}.log

        echo ""
        echo "常见失败原因:"
        echo "1. 后端节点配置错误或无法连接"
        echo "2. Geo 数据文件缺失或损坏"
        echo "3. 分流规则配置错误"
        echo "4. Xray 版本不兼容"
        exit 1
    fi

    # 检查配置文件
    if [ -f "$XRAY_CONFIG" ]; then
        echo "✓ Xray 配置文件已生成"
    else
        echo "✗ Xray 配置文件未生成"
    fi

    # 检查 nftables 规则
    if nft list ruleset 2>/dev/null | grep -q "passwall"; then
        RULE_COUNT=$(nft list ruleset 2>/dev/null | grep -c "passwall")
        echo "✓ nftables 规则已生成 ($RULE_COUNT 条)"
    else
        echo "✗ nftables 规则未生成"
    fi

    # 测试网络
    echo ""
    echo "测试网络连接..."
    sleep 2

    if timeout 5 curl -I -s https://www.google.com >/dev/null 2>&1; then
        echo "✓ 可以访问 Google - 代理工作正常!"
    else
        echo "⚠️  无法访问 Google"
        echo "   可能原因:"
        echo "   - 节点本身无法连接"
        echo "   - 需要等待更长时间"
        echo "   - 分流规则需要调整"
    fi

    # DNS 测试
    echo ""
    echo "测试 DNS 解析..."
    for domain in google.com openai.com claude.ai; do
        if nslookup "$domain" >/dev/null 2>&1; then
            IP=$(nslookup "$domain" 2>/dev/null | grep -A1 "Name:" | tail -1 | awk '{print $2}')
            echo "✓ $domain -> $IP"
        else
            echo "✗ $domain 解析失败"
        fi
    done
fi

# ============================================
# 总结和建议
# ============================================
echo ""
echo "========================================"
echo "  诊断和修复完成"
echo "========================================"
echo ""

if pgrep xray >/dev/null 2>&1 && nft list ruleset 2>/dev/null | grep -q "passwall"; then
    echo "✓ 所有检查通过，分流节点应该可以正常工作了！"
    echo ""
    echo "使用技巧:"
    echo "1. 在 LuCI 界面可以实时查看分流规则"
    echo "   服务 -> PassWall -> 分流规则"
    echo ""
    echo "2. 可以为不同的域名/IP 配置不同的后端节点"
    echo "   例如: OpenAI 走节点A, Netflix 走节点B"
    echo ""
    echo "3. 查看实时日志:"
    echo "   tail -f /tmp/log/passwall.log"
else
    echo "⚠️  还有一些问题需要解决"
    echo ""
    echo "请检查:"
    echo "1. 后端节点是否可用 (在 LuCI 界面测试节点连接)"
    echo "2. 分流规则是否正确配置"
    echo "3. 查看详细日志: tail -50 /tmp/log/passwall.log"
    echo ""
    echo "如需进一步帮助，请提供:"
    echo "- 完整配置: uci show passwall > /tmp/passwall-config.txt"
    echo "- 完整日志: cat /tmp/log/passwall.log > /tmp/passwall-full.log"
    echo "- Xray 配置: cat $XRAY_CONFIG > /tmp/xray-config.json"
fi

echo ""
