#!/bin/sh
# Passwall Specific Fix for Your Issues
# Based on diagnostic results

GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

CONFIG="passwall"

print_header() {
    echo ""
    echo "${BLUE}========================================${NC}"
    echo "${BLUE}  $1${NC}"
    echo "${BLUE}========================================${NC}"
}

print_success() {
    echo "${GREEN}✓${NC} $1"
}

print_error() {
    echo "${RED}✗${NC} $1"
}

print_warning() {
    echo "${YELLOW}⚠${NC} $1"
}

print_header "Passwall 问题修复 - 基于诊断结果"

echo "根据诊断结果,发现以下问题:"
echo "1. ✗ nftables 透明代理规则未生成 (关键问题!)"
echo "2. ✗ 缺少 geosite.dat 文件"
echo "3. ⚠ DNS 配置不完整"
echo "4. ⚠ AI 服务端口无法连接"
echo ""

# Issue 1: Missing nftables rules - CRITICAL
print_header "修复 1: 重建 nftables 透明代理规则"

echo "这是导致无法翻墙的根本原因!"
echo "即使代理进程运行,没有透明代理规则流量也不会被转发。"
echo ""
echo "执行以下操作:"
echo "1. 检查防火墙配置"
echo "2. 清理旧规则"
echo "3. 重启 Passwall 服务"
echo "4. 验证规则是否生成"
echo ""
echo "是否继续? (y/n)"
read -r answer

if [ "$answer" = "y" ] || [ "$answer" = "Y" ]; then
    echo ""
    echo "步骤 1: 检查防火墙状态..."
    /etc/init.d/firewall status

    echo ""
    echo "步骤 2: 停止 Passwall..."
    /etc/init.d/passwall stop
    sleep 2

    echo ""
    echo "步骤 3: 清理临时文件..."
    rm -rf /tmp/etc/${CONFIG}/*
    rm -rf /var/lock/${CONFIG}*.lock
    print_success "临时文件已清理"

    echo ""
    echo "步骤 4: 重启防火墙..."
    /etc/init.d/firewall restart
    sleep 3

    echo ""
    echo "步骤 5: 启动 Passwall..."
    /etc/init.d/passwall start
    sleep 5

    echo ""
    echo "步骤 6: 验证 nftables 规则..."
    if nft list ruleset 2>/dev/null | grep -q "passwall"; then
        print_success "nftables 规则已成功生成!"
        echo ""
        echo "Passwall 相关链:"
        nft list ruleset 2>/dev/null | grep -E "chain.*passwall" | head -10
    else
        print_error "nftables 规则仍然未生成!"
        echo ""
        echo "可能的原因:"
        echo "1. 防火墙配置冲突"
        echo "2. nftables 规则文件格式错误"
        echo "3. 权限问题"
        echo ""
        echo "请检查日志:"
        echo "  tail -50 /tmp/log/passwall.log"
        echo ""
        echo "尝试手动加载规则:"
        if [ -f "/tmp/etc/${CONFIG}/rule.nft" ]; then
            echo "发现规则文件: /tmp/etc/${CONFIG}/rule.nft"
            echo "尝试手动加载..."
            nft -f /tmp/etc/${CONFIG}/rule.nft 2>&1
        else
            print_error "规则文件不存在: /tmp/etc/${CONFIG}/rule.nft"
        fi
    fi
else
    print_warning "已跳过"
fi

# Issue 2: Missing geosite.dat
print_header "修复 2: 下载 geosite.dat"

echo "当前缺少 geosite.dat,这会影响域名分流。"
echo "GeoIP 数据已存在 (19.8M),只需要下载 geosite.dat。"
echo ""
echo "是否下载? (y/n)"
read -r answer

if [ "$answer" = "y" ] || [ "$answer" = "Y" ]; then
    mkdir -p /usr/share/v2ray

    echo ""
    echo "选择下载源:"
    echo "1) GitHub 官方 (可能较慢)"
    echo "2) ghproxy 镜像 (推荐)"
    echo "3) jsDelivr CDN"
    echo ""
    echo -n "请选择 [1-3]: "
    read -r source

    case "$source" in
        1)
            URL="https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geosite.dat"
            ;;
        2)
            URL="https://ghproxy.com/https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geosite.dat"
            ;;
        3)
            URL="https://cdn.jsdelivr.net/gh/Loyalsoldier/v2ray-rules-dat@release/geosite.dat"
            ;;
        *)
            print_error "无效选择"
            URL=""
            ;;
    esac

    if [ -n "$URL" ]; then
        echo ""
        echo "下载 geosite.dat 从: $URL"

        if command -v wget >/dev/null 2>&1; then
            wget -O /usr/share/v2ray/geosite.dat "$URL" 2>&1
        elif command -v curl >/dev/null 2>&1; then
            curl -L -o /usr/share/v2ray/geosite.dat "$URL" 2>&1
        else
            print_error "需要 wget 或 curl"
        fi

        if [ -f "/usr/share/v2ray/geosite.dat" ] && [ -s "/usr/share/v2ray/geosite.dat" ]; then
            SIZE=$(du -h /usr/share/v2ray/geosite.dat | awk '{print $1}')
            print_success "geosite.dat 下载成功! 大小: ${SIZE}"

            echo ""
            echo "重启 Passwall 以应用新数据..."
            /etc/init.d/passwall restart
            sleep 3
            print_success "服务已重启"
        else
            print_error "geosite.dat 下载失败或文件为空"
        fi
    fi
else
    print_warning "已跳过"
fi

# Issue 3: DNS Configuration
print_header "修复 3: 完善 DNS 配置"

echo "当前 DNS 配置:"
echo "  模式: dns2tcp"
echo "  国内 DNS: 未设置"
echo "  可信 DNS: 未设置"
echo ""
echo "建议配置 SmartDNS 或 ChinaDNS-NG 以获得更好的解析效果。"
echo ""
echo "选择 DNS 方案:"
echo "1) SmartDNS (推荐,智能分流)"
echo "2) ChinaDNS-NG (当前在用,但需要配置上游)"
echo "3) 保持 dns2tcp (配置上游 DNS)"
echo "4) 跳过"
echo ""
echo -n "请选择 [1-4]: "
read -r dns_choice

case "$dns_choice" in
    1)
        echo ""
        echo "配置 SmartDNS..."
        uci set ${CONFIG}.@global[0].dns_mode='smartdns'
        uci set ${CONFIG}.@global[0].up_china_dns='223.5.5.5'
        uci set ${CONFIG}.@global[0].up_trust_dns='tcp://8.8.8.8'
        uci commit ${CONFIG}
        print_success "SmartDNS 已配置"

        echo "重启服务..."
        /etc/init.d/passwall restart
        sleep 3
        ;;
    2)
        echo ""
        echo "配置 ChinaDNS-NG 上游 DNS..."
        uci set ${CONFIG}.@global[0].dns_mode='chinadns-ng'
        uci set ${CONFIG}.@global[0].up_china_dns='223.5.5.5,202.96.134.133'
        uci set ${CONFIG}.@global[0].up_trust_dns='tcp://1.1.1.1'
        uci commit ${CONFIG}
        print_success "ChinaDNS-NG 已配置"

        echo "重启服务..."
        /etc/init.d/passwall restart
        sleep 3
        ;;
    3)
        echo ""
        echo "配置 dns2tcp 上游 DNS..."
        uci set ${CONFIG}.@global[0].up_china_dns='223.5.5.5'
        uci set ${CONFIG}.@global[0].up_trust_dns='tcp://8.8.8.8'
        uci commit ${CONFIG}
        print_success "dns2tcp 已配置"

        echo "重启服务..."
        /etc/init.d/passwall restart
        sleep 3
        ;;
    *)
        print_warning "已跳过 DNS 配置"
        ;;
esac

# Issue 4: AI Services Access
print_header "修复 4: 添加 AI 服务域名到代理规则"

echo "确保 OpenAI 和 Anthropic 的域名走代理。"
echo ""
echo "是否添加? (y/n)"
read -r answer

if [ "$answer" = "y" ] || [ "$answer" = "Y" ]; then
    PROXY_HOST_FILE="/usr/share/passwall/rules/proxy_host"

    # Backup
    if [ -f "${PROXY_HOST_FILE}" ]; then
        cp "${PROXY_HOST_FILE}" "${PROXY_HOST_FILE}.bak.$(date +%s)" 2>/dev/null
        print_success "已备份原规则文件"
    fi

    # Add domains
    AI_DOMAINS="openai.com anthropic.com chatgpt.com"

    for domain in $AI_DOMAINS; do
        if [ -f "${PROXY_HOST_FILE}" ]; then
            if ! grep -q "^${domain}$" "${PROXY_HOST_FILE}" 2>/dev/null; then
                echo "${domain}" >> "${PROXY_HOST_FILE}"
                print_success "已添加 ${domain}"
            else
                echo "${domain} 已存在"
            fi
        else
            echo "${domain}" > "${PROXY_HOST_FILE}"
            print_success "已创建并添加 ${domain}"
        fi
    done

    echo ""
    echo "重启服务以应用规则..."
    /etc/init.d/passwall restart
    sleep 3
    print_success "服务已重启"
else
    print_warning "已跳过"
fi

# Final verification
print_header "最终验证"

echo "检查关键服务状态..."
echo ""

# Check V2ray process
if pgrep v2ray >/dev/null 2>&1; then
    print_success "V2ray 进程运行中"
else
    print_error "V2ray 进程未运行"
fi

# Check nftables rules
if nft list ruleset 2>/dev/null | grep -q "passwall"; then
    print_success "nftables 规则已存在"
    RULE_COUNT=$(nft list ruleset 2>/dev/null | grep -c "passwall")
    echo "  规则数量: ${RULE_COUNT}"
else
    print_error "nftables 规则仍然缺失!"
fi

# Check geosite.dat
if [ -f "/usr/share/v2ray/geosite.dat" ]; then
    SIZE=$(du -h /usr/share/v2ray/geosite.dat | awk '{print $1}')
    print_success "geosite.dat 存在 (${SIZE})"
else
    print_error "geosite.dat 仍然缺失"
fi

# DNS test
echo ""
echo "测试 DNS 解析..."
for domain in google.com openai.com claude.ai; do
    if nslookup "$domain" >/dev/null 2>&1; then
        IP=$(nslookup "$domain" 2>/dev/null | grep -A1 "Name:" | tail -1 | awk '{print $2}')
        print_success "${domain} -> ${IP}"
    else
        print_error "${domain} 解析失败"
    fi
done

# Network test
echo ""
echo "测试网络连接..."
if curl -I -s -m 5 https://www.google.com >/dev/null 2>&1; then
    print_success "可以访问 Google"
else
    print_warning "无法访问 Google (可能是节点问题或规则未生效)"
fi

print_header "修复完成"

echo ""
echo "如果还有问题,请:"
echo "1. 查看日志: tail -50 /tmp/log/passwall.log"
echo "2. 检查 nftables 规则: nft list ruleset | grep -A 20 passwall"
echo "3. 测试节点: 在 LuCI 界面进行节点 Ping 测试"
echo "4. 尝试切换到全局代理模式测试:"
echo "   uci set passwall.@global[0].tcp_proxy_mode='global'"
echo "   uci commit passwall"
echo "   /etc/init.d/passwall restart"
echo ""
