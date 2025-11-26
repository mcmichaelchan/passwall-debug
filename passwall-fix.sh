#!/bin/sh
# Passwall Quick Fix Script
# Version: 1.0
# Usage: sh passwall-fix.sh [option]

GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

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

show_menu() {
    clear
    echo "========================================"
    echo "  Passwall 快速修复工具"
    echo "========================================"
    echo ""
    echo "请选择修复选项:"
    echo ""
    echo "1) 修复 Xray 分流模式问题"
    echo "2) 修复 DNS 解析问题"
    echo "3) 修复 ChatGPT/Claude 访问问题"
    echo "4) 重置透明代理规则"
    echo "5) 完全重启 Passwall 服务"
    echo "6) 下载缺失的 GeoIP/GeoSite 数据"
    echo "7) 检查并修复节点配置"
    echo "8) 查看实时日志"
    echo "9) 导出诊断信息"
    echo "0) 退出"
    echo ""
    echo -n "请输入选项 [0-9]: "
}

# Fix 1: Xray Shunt Mode Issues
fix_xray_shunt() {
    print_header "修复 Xray 分流模式"

    # Check if using Xray
    TCP_NODE=$(uci -q get ${CONFIG}.@global[0].tcp_node)
    if [ -z "$TCP_NODE" ]; then
        print_error "未配置 TCP 节点"
        return 1
    fi

    NODE_TYPE=$(uci -q get ${CONFIG}.${TCP_NODE}.type)
    if [ "$NODE_TYPE" != "Xray" ]; then
        print_warning "当前节点不是 Xray 类型 (${NODE_TYPE})"
        echo "此修复仅适用于 Xray 节点"
        return 1
    fi

    echo "检查 GeoIP/GeoSite 数据文件..."
    if [ ! -f "/usr/share/v2ray/geoip.dat" ]; then
        print_error "缺少 geoip.dat 文件"
        echo "请选择选项 6 下载 GeoIP 数据"
    else
        print_success "geoip.dat 文件存在"
    fi

    if [ ! -f "/usr/share/v2ray/geosite.dat" ]; then
        print_error "缺少 geosite.dat 文件"
        echo "请选择选项 6 下载 GeoSite 数据"
    else
        print_success "geosite.dat 文件存在"
    fi

    echo ""
    echo "当前分流模式配置:"
    echo "TCP 代理模式: $(uci -q get ${CONFIG}.@global[0].tcp_proxy_mode)"
    echo "UDP 代理模式: $(uci -q get ${CONFIG}.@global[0].udp_proxy_mode)"

    echo ""
    echo "建议的分流模式设置:"
    echo "- gfwlist: 仅代理被墙网站"
    echo "- chnroute: 国外流量走代理,国内直连"
    echo "- global: 全局代理"
    echo ""

    echo "是否要切换到 gfwlist 模式? (y/n)"
    read -r answer
    if [ "$answer" = "y" ] || [ "$answer" = "Y" ]; then
        uci set ${CONFIG}.@global[0].tcp_proxy_mode='gfwlist'
        uci set ${CONFIG}.@global[0].udp_proxy_mode='gfwlist'
        uci commit ${CONFIG}
        print_success "已切换到 gfwlist 模式"
        echo "重启 Passwall 服务..."
        /etc/init.d/passwall restart
        print_success "服务已重启"
    fi
}

# Fix 2: DNS Resolution Issues
fix_dns() {
    print_header "修复 DNS 解析问题"

    echo "当前 DNS 配置:"
    DNS_MODE=$(uci -q get ${CONFIG}.@global[0].dns_mode)
    echo "DNS 模式: ${DNS_MODE:-未设置}"

    UP_CHINA_DNS=$(uci -q get ${CONFIG}.@global[0].up_china_dns)
    echo "国内 DNS: ${UP_CHINA_DNS:-未设置}"

    UP_TRUST_DNS=$(uci -q get ${CONFIG}.@global[0].up_trust_dns)
    echo "可信 DNS: ${UP_TRUST_DNS:-未设置}"

    echo ""
    echo "推荐 DNS 配置:"
    echo ""
    echo "1) 使用 SmartDNS (推荐)"
    echo "   - 国内 DNS: 223.5.5.5"
    echo "   - 可信 DNS: tcp://8.8.8.8"
    echo ""
    echo "2) 使用 ChinaDNS-NG"
    echo "   - 国内 DNS: 223.5.5.5"
    echo "   - 可信 DNS: tcp://1.1.1.1"
    echo ""
    echo "3) 使用 DNS2SOCKS (通过代理解析)"
    echo "   - 国内 DNS: 119.29.29.29"
    echo "   - 可信 DNS: 使用代理节点解析"
    echo ""

    echo "选择 DNS 方案 [1-3, 0=跳过]: "
    read -r choice

    case "$choice" in
        1)
            uci set ${CONFIG}.@global[0].dns_mode='smartdns'
            uci set ${CONFIG}.@global[0].up_china_dns='223.5.5.5'
            uci set ${CONFIG}.@global[0].up_trust_dns='tcp://8.8.8.8'
            uci commit ${CONFIG}
            print_success "已配置 SmartDNS"
            ;;
        2)
            uci set ${CONFIG}.@global[0].dns_mode='chinadns-ng'
            uci set ${CONFIG}.@global[0].up_china_dns='223.5.5.5'
            uci set ${CONFIG}.@global[0].up_trust_dns='tcp://1.1.1.1'
            uci commit ${CONFIG}
            print_success "已配置 ChinaDNS-NG"
            ;;
        3)
            uci set ${CONFIG}.@global[0].dns_mode='dns2socks'
            uci set ${CONFIG}.@global[0].up_china_dns='119.29.29.29'
            uci commit ${CONFIG}
            print_success "已配置 DNS2SOCKS"
            ;;
        *)
            print_warning "跳过 DNS 配置"
            return 0
            ;;
    esac

    echo ""
    echo "重启 Passwall 服务以应用 DNS 配置..."
    /etc/init.d/passwall restart
    print_success "服务已重启"

    echo ""
    echo "测试 DNS 解析..."
    sleep 3
    if nslookup google.com >/dev/null 2>&1; then
        print_success "DNS 解析测试通过"
    else
        print_error "DNS 解析测试失败"
    fi
}

# Fix 3: ChatGPT/Claude Access Issues
fix_ai_services() {
    print_header "修复 ChatGPT/Claude 访问问题"

    echo "这些服务访问失败的常见原因:"
    echo "1. DNS 解析问题"
    echo "2. TLS 指纹识别 (需要 uTLS 或 XTLS-Vision)"
    echo "3. 域名未加入分流规则"
    echo "4. 节点本身被封禁"
    echo ""

    # Check if domains can be resolved
    echo "检查域名解析..."
    AI_DOMAINS="chat.openai.com api.openai.com claude.ai api.anthropic.com"
    FAILED_DOMAINS=""

    for domain in $AI_DOMAINS; do
        if nslookup "$domain" >/dev/null 2>&1; then
            IP=$(nslookup "$domain" 2>/dev/null | grep -A1 "Name:" | tail -1 | awk '{print $2}')
            print_success "${domain} -> ${IP}"
        else
            print_error "${domain} 解析失败"
            FAILED_DOMAINS="${FAILED_DOMAINS} ${domain}"
        fi
    done

    if [ -n "$FAILED_DOMAINS" ]; then
        print_warning "部分域名解析失败,建议先修复 DNS (选项 2)"
    fi

    echo ""
    echo "检查节点配置..."
    TCP_NODE=$(uci -q get ${CONFIG}.@global[0].tcp_node)
    if [ -n "$TCP_NODE" ]; then
        NODE_TYPE=$(uci -q get ${CONFIG}.${TCP_NODE}.type)
        echo "当前节点类型: ${NODE_TYPE}"

        if [ "$NODE_TYPE" = "Xray" ]; then
            # Check TLS settings
            TLS=$(uci -q get ${CONFIG}.${TCP_NODE}.tls)
            FLOW=$(uci -q get ${CONFIG}.${TCP_NODE}.flow)
            echo "TLS: ${TLS:-false}"
            echo "Flow: ${FLOW:-无}"

            if [ "$TLS" = "1" ]; then
                if [ -z "$FLOW" ] || [ "$FLOW" = "none" ]; then
                    print_warning "建议启用 XTLS-Vision 或 uTLS 绕过 TLS 指纹识别"
                    echo ""
                    echo "是否启用 xtls-rprx-vision flow? (y/n)"
                    read -r answer
                    if [ "$answer" = "y" ] || [ "$answer" = "Y" ]; then
                        uci set ${CONFIG}.${TCP_NODE}.flow='xtls-rprx-vision'
                        uci commit ${CONFIG}
                        print_success "已启用 xtls-rprx-vision"
                        echo "重启服务..."
                        /etc/init.d/passwall restart
                    fi
                fi
            fi
        fi
    fi

    echo ""
    echo "添加 AI 服务域名到代理规则..."
    echo ""
    echo "这将确保 OpenAI 和 Anthropic 的域名走代理"
    echo "是否继续? (y/n)"
    read -r answer

    if [ "$answer" = "y" ] || [ "$answer" = "Y" ]; then
        PROXY_HOST_FILE="/usr/share/passwall/rules/proxy_host"

        # Backup
        cp "${PROXY_HOST_FILE}" "${PROXY_HOST_FILE}.bak" 2>/dev/null

        # Add domains if not exists
        for domain in openai.com anthropic.com; do
            if ! grep -q "^${domain}$" "${PROXY_HOST_FILE}" 2>/dev/null; then
                echo "${domain}" >> "${PROXY_HOST_FILE}"
                print_success "已添加 ${domain}"
            else
                echo "${domain} 已存在"
            fi
        done

        print_success "域名规则已更新"
        echo "重启服务..."
        /etc/init.d/passwall restart
        print_success "服务已重启"
    fi
}

# Fix 4: Reset Transparent Proxy Rules
reset_proxy_rules() {
    print_header "重置透明代理规则"

    echo "这将清除并重建 nftables 透明代理规则"
    echo "是否继续? (y/n)"
    read -r answer

    if [ "$answer" != "y" ] && [ "$answer" != "Y" ]; then
        print_warning "已取消"
        return 0
    fi

    echo "清除现有规则..."
    nft flush ruleset 2>/dev/null
    print_success "已清除 nftables 规则"

    echo "重启防火墙..."
    /etc/init.d/firewall restart
    sleep 2

    echo "重启 Passwall..."
    /etc/init.d/passwall restart
    sleep 3

    if nft list ruleset 2>/dev/null | grep -q "chain passwall"; then
        print_success "透明代理规则已重建"
    else
        print_error "透明代理规则重建失败,请检查日志"
    fi
}

# Fix 5: Full Restart
full_restart() {
    print_header "完全重启 Passwall 服务"

    echo "这将执行以下操作:"
    echo "1. 停止 Passwall 服务"
    echo "2. 清理临时文件"
    echo "3. 重启防火墙"
    echo "4. 重新启动 Passwall"
    echo ""
    echo "是否继续? (y/n)"
    read -r answer

    if [ "$answer" != "y" ] && [ "$answer" != "Y" ]; then
        print_warning "已取消"
        return 0
    fi

    echo "停止 Passwall..."
    /etc/init.d/passwall stop
    sleep 2

    echo "清理临时文件..."
    rm -rf /tmp/etc/${CONFIG}/*
    rm -rf /var/lock/${CONFIG}*.lock
    print_success "临时文件已清理"

    echo "重启防火墙..."
    /etc/init.d/firewall restart
    sleep 2

    echo "启动 Passwall..."
    /etc/init.d/passwall start
    sleep 3

    # Check status
    if pgrep -f "xray\|v2ray\|sing-box\|ss-\|ssr-\|trojan" >/dev/null 2>&1; then
        print_success "Passwall 已成功启动"
    else
        print_error "Passwall 启动失败,请查看日志"
    fi
}

# Fix 6: Download GeoIP/GeoSite Data
download_geodata() {
    print_header "下载 GeoIP/GeoSite 数据"

    if ! command -v wget >/dev/null 2>&1 && ! command -v curl >/dev/null 2>&1; then
        print_error "需要 wget 或 curl 工具"
        return 1
    fi

    echo "选择下载源:"
    echo "1) GitHub (官方源,可能较慢)"
    echo "2) ghproxy.com (GitHub 代理)"
    echo "3) 使用 Passwall 内置规则更新"
    echo ""
    echo -n "请选择 [1-3]: "
    read -r choice

    GEOIP_URL=""
    GEOSITE_URL=""

    case "$choice" in
        1)
            GEOIP_URL="https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geoip.dat"
            GEOSITE_URL="https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geosite.dat"
            ;;
        2)
            GEOIP_URL="https://ghproxy.com/https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geoip.dat"
            GEOSITE_URL="https://ghproxy.com/https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geosite.dat"
            ;;
        3)
            echo "使用 Passwall LuCI 界面的规则更新功能"
            echo "路径: 服务 -> PassWall -> 规则管理 -> 更新"
            return 0
            ;;
        *)
            print_warning "无效选择"
            return 1
            ;;
    esac

    mkdir -p /usr/share/v2ray

    echo "下载 geoip.dat..."
    if command -v wget >/dev/null 2>&1; then
        wget -O /usr/share/v2ray/geoip.dat "$GEOIP_URL"
    else
        curl -L -o /usr/share/v2ray/geoip.dat "$GEOIP_URL"
    fi

    if [ -f "/usr/share/v2ray/geoip.dat" ] && [ -s "/usr/share/v2ray/geoip.dat" ]; then
        print_success "geoip.dat 下载成功"
    else
        print_error "geoip.dat 下载失败"
    fi

    echo "下载 geosite.dat..."
    if command -v wget >/dev/null 2>&1; then
        wget -O /usr/share/v2ray/geosite.dat "$GEOSITE_URL"
    else
        curl -L -o /usr/share/v2ray/geosite.dat "$GEOSITE_URL"
    fi

    if [ -f "/usr/share/v2ray/geosite.dat" ] && [ -s "/usr/share/v2ray/geosite.dat" ]; then
        print_success "geosite.dat 下载成功"
    else
        print_error "geosite.dat 下载失败"
    fi

    echo ""
    echo "重启 Passwall 以应用新数据..."
    /etc/init.d/passwall restart
    print_success "完成"
}

# Fix 7: Check and Fix Node Configuration
check_node_config() {
    print_header "检查节点配置"

    TCP_NODE=$(uci -q get ${CONFIG}.@global[0].tcp_node)
    if [ -z "$TCP_NODE" ] || [ "$TCP_NODE" = "nil" ]; then
        print_error "未配置 TCP 节点"
        return 1
    fi

    echo "TCP 节点 ID: ${TCP_NODE}"
    echo ""

    # Get node details
    NODE_TYPE=$(uci -q get ${CONFIG}.${TCP_NODE}.type)
    NODE_ADDRESS=$(uci -q get ${CONFIG}.${TCP_NODE}.address)
    NODE_PORT=$(uci -q get ${CONFIG}.${TCP_NODE}.port)
    NODE_REMARKS=$(uci -q get ${CONFIG}.${TCP_NODE}.remarks)

    echo "节点信息:"
    echo "  名称: ${NODE_REMARKS:-未命名}"
    echo "  类型: ${NODE_TYPE}"
    echo "  地址: ${NODE_ADDRESS}"
    echo "  端口: ${NODE_PORT}"

    # Test connectivity
    echo ""
    echo "测试节点连接性..."
    if ping -c 2 -W 2 "$NODE_ADDRESS" >/dev/null 2>&1; then
        print_success "节点 IP 可达"
    else
        print_warning "节点 IP 不可达 (可能正常,某些服务器禁用 ICMP)"
    fi

    if command -v nc >/dev/null 2>&1; then
        if timeout 3 nc -zw2 "$NODE_ADDRESS" "$NODE_PORT" 2>/dev/null; then
            print_success "节点端口 ${NODE_PORT} 可连接"
        else
            print_warning "节点端口 ${NODE_PORT} 无法连接"
        fi
    fi

    # Show full node config
    echo ""
    echo "完整节点配置:"
    uci show ${CONFIG}.${TCP_NODE}

    echo ""
    echo "是否要测试此节点? (y/n)"
    read -r answer
    if [ "$answer" = "y" ] || [ "$answer" = "Y" ]; then
        echo "通过代理测试 Google 连接..."
        # This would require the proxy to be running
        print_warning "请确保节点已启动,然后尝试访问国外网站"
    fi
}

# Fix 8: View Real-time Logs
view_logs() {
    print_header "实时日志监控"

    LOG_FILE="/tmp/log/${CONFIG}.log"
    if [ ! -f "$LOG_FILE" ]; then
        print_error "日志文件不存在: ${LOG_FILE}"
        return 1
    fi

    echo "监控日志文件: ${LOG_FILE}"
    echo "按 Ctrl+C 退出"
    echo ""
    tail -f "$LOG_FILE"
}

# Fix 9: Export Diagnostic Information
export_diagnostic() {
    print_header "导出诊断信息"

    OUTPUT_DIR="/tmp/passwall-diagnostic"
    mkdir -p "$OUTPUT_DIR"

    echo "导出配置..."
    uci show ${CONFIG} > "$OUTPUT_DIR/config.txt" 2>&1

    echo "导出日志..."
    cp "/tmp/log/${CONFIG}.log" "$OUTPUT_DIR/passwall.log" 2>/dev/null

    echo "导出进程信息..."
    ps | grep -E "xray|v2ray|sing-box|ss-|ssr-|trojan|hysteria|smartdns|chinadns" > "$OUTPUT_DIR/processes.txt"

    echo "导出 nftables 规则..."
    nft list ruleset > "$OUTPUT_DIR/nftables.txt" 2>&1

    echo "导出网络信息..."
    ip addr > "$OUTPUT_DIR/ip-addr.txt"
    ip route > "$OUTPUT_DIR/ip-route.txt"

    echo "导出 DNS 测试..."
    for domain in google.com baidu.com openai.com claude.ai; do
        echo "=== ${domain} ===" >> "$OUTPUT_DIR/dns-test.txt"
        nslookup "$domain" >> "$OUTPUT_DIR/dns-test.txt" 2>&1
        echo "" >> "$OUTPUT_DIR/dns-test.txt"
    done

    # Create archive if tar is available
    if command -v tar >/dev/null 2>&1; then
        cd /tmp
        tar czf passwall-diagnostic.tar.gz passwall-diagnostic/
        print_success "诊断信息已打包: /tmp/passwall-diagnostic.tar.gz"
        echo "文件大小: $(du -h /tmp/passwall-diagnostic.tar.gz | awk '{print $1}')"
    else
        print_success "诊断信息已导出到: ${OUTPUT_DIR}/"
    fi

    echo ""
    echo "可通过 SCP 或 LuCI 文件管理器下载这些文件"
}

# Main menu loop
main() {
    if [ -n "$1" ]; then
        case "$1" in
            1) fix_xray_shunt ;;
            2) fix_dns ;;
            3) fix_ai_services ;;
            4) reset_proxy_rules ;;
            5) full_restart ;;
            6) download_geodata ;;
            7) check_node_config ;;
            8) view_logs ;;
            9) export_diagnostic ;;
            *) echo "无效选项"; exit 1 ;;
        esac
        exit 0
    fi

    while true; do
        show_menu
        read -r option
        echo ""

        case "$option" in
            1) fix_xray_shunt ;;
            2) fix_dns ;;
            3) fix_ai_services ;;
            4) reset_proxy_rules ;;
            5) full_restart ;;
            6) download_geodata ;;
            7) check_node_config ;;
            8) view_logs ;;
            9) export_diagnostic ;;
            0) echo "退出"; exit 0 ;;
            *) print_error "无效选项" ;;
        esac

        echo ""
        echo "按 Enter 键继续..."
        read -r
    done
}

main "$@"
