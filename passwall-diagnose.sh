#!/bin/sh
# Passwall Comprehensive Diagnostic Script
# Version: 1.0
# Usage: sh passwall-diagnose.sh

GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

CONFIG="passwall"
LOG_FILE="/tmp/log/${CONFIG}.log"

echo "========================================"
echo "  Passwall 诊断脚本 v1.0"
echo "========================================"
echo ""

# Function to print section header
print_header() {
    echo ""
    echo "${BLUE}========================================${NC}"
    echo "${BLUE}  $1${NC}"
    echo "${BLUE}========================================${NC}"
}

# Function to print success
print_success() {
    echo "${GREEN}✓${NC} $1"
}

# Function to print error
print_error() {
    echo "${RED}✗${NC} $1"
}

# Function to print warning
print_warning() {
    echo "${YELLOW}⚠${NC} $1"
}

# 1. System Information
print_header "1. 系统信息"
echo "OpenWrt 版本: $(cat /etc/openwrt_release | grep DISTRIB_DESCRIPTION | cut -d"'" -f2)"
echo "内核版本: $(uname -r)"
echo "架构: $(uname -m)"
echo "当前时间: $(date '+%Y-%m-%d %H:%M:%S')"
echo "系统运行时间: $(uptime | awk '{print $3,$4}' | sed 's/,$//')"

# 2. Passwall Version and Status
print_header "2. Passwall 版本和状态"
if [ -f "/usr/lib/opkg/info/luci-app-passwall.control" ]; then
    PKG_VERSION=$(grep "Version:" /usr/lib/opkg/info/luci-app-passwall.control | awk '{print $2}')
    print_success "Passwall 版本: ${PKG_VERSION}"
else
    print_error "未找到 Passwall 安装信息"
fi

# Check service status
if /etc/init.d/passwall enabled 2>/dev/null; then
    print_success "Passwall 服务已启用"
else
    print_error "Passwall 服务未启用"
fi

if [ "$(uci -q get ${CONFIG}.@global[0].enabled)" = "1" ]; then
    print_success "Passwall 全局开关: 已开启"
else
    print_error "Passwall 全局开关: 已关闭"
fi

# 3. Current Configuration
print_header "3. 当前配置"

# Proxy mode
PROXY_MODE=$(uci -q get ${CONFIG}.@global[0].tcp_proxy_mode)
echo "TCP 代理模式: ${PROXY_MODE:-未设置}"

UDP_PROXY_MODE=$(uci -q get ${CONFIG}.@global[0].udp_proxy_mode)
echo "UDP 代理模式: ${UDP_PROXY_MODE:-未设置}"

# Current nodes
TCP_NODE=$(uci -q get ${CONFIG}.@global[0].tcp_node)
if [ -n "$TCP_NODE" ] && [ "$TCP_NODE" != "nil" ]; then
    TCP_NODE_TYPE=$(uci -q get ${CONFIG}.${TCP_NODE}.type)
    TCP_NODE_ADDRESS=$(uci -q get ${CONFIG}.${TCP_NODE}.address)
    TCP_NODE_PORT=$(uci -q get ${CONFIG}.${TCP_NODE}.port)
    TCP_NODE_REMARKS=$(uci -q get ${CONFIG}.${TCP_NODE}.remarks)
    print_success "TCP 节点: ${TCP_NODE_REMARKS:-未命名} (${TCP_NODE_TYPE})"
    echo "  - 地址: ${TCP_NODE_ADDRESS}:${TCP_NODE_PORT}"
else
    print_error "TCP 节点: 未配置"
fi

UDP_NODE=$(uci -q get ${CONFIG}.@global[0].udp_node)
if [ -n "$UDP_NODE" ] && [ "$UDP_NODE" != "nil" ] && [ "$UDP_NODE" != "tcp" ]; then
    UDP_NODE_TYPE=$(uci -q get ${CONFIG}.${UDP_NODE}.type)
    UDP_NODE_REMARKS=$(uci -q get ${CONFIG}.${UDP_NODE}.remarks)
    print_success "UDP 节点: ${UDP_NODE_REMARKS:-未命名} (${UDP_NODE_TYPE})"
elif [ "$UDP_NODE" = "tcp" ]; then
    echo "UDP 节点: 与 TCP 节点相同"
else
    print_warning "UDP 节点: 未配置"
fi

# 4. DNS Configuration
print_header "4. DNS 配置"

DNS_MODE=$(uci -q get ${CONFIG}.@global[0].dns_mode)
echo "DNS 模式: ${DNS_MODE:-未设置}"

UP_CHINA_DNS=$(uci -q get ${CONFIG}.@global[0].up_china_dns)
echo "国内 DNS: ${UP_CHINA_DNS:-未设置}"

UP_TRUST_DNS=$(uci -q get ${CONFIG}.@global[0].up_trust_dns)
echo "可信 DNS: ${UP_TRUST_DNS:-未设置}"

# Check SmartDNS
if pgrep smartdns >/dev/null 2>&1; then
    print_success "SmartDNS 运行中 (PID: $(pgrep smartdns))"
else
    print_warning "SmartDNS 未运行"
fi

# Check ChinaDNS-NG
if pgrep chinadns-ng >/dev/null 2>&1; then
    print_success "ChinaDNS-NG 运行中 (PID: $(pgrep chinadns-ng))"
else
    print_warning "ChinaDNS-NG 未运行"
fi

# Check DNS2SOCKS
if pgrep dns2socks >/dev/null 2>&1; then
    print_success "DNS2SOCKS 运行中 (PID: $(pgrep dns2socks))"
else
    print_warning "DNS2SOCKS 未运行"
fi

# 5. Running Proxy Processes
print_header "5. 代理进程状态"

check_process() {
    local process_name=$1
    local friendly_name=$2
    if pgrep -f "$process_name" >/dev/null 2>&1; then
        local pid=$(pgrep -f "$process_name")
        local cmdline=$(ps | grep "$pid" | grep -v grep)
        print_success "${friendly_name} 运行中 (PID: ${pid})"
        echo "  命令: ${cmdline}"
    else
        print_warning "${friendly_name} 未运行"
    fi
}

check_process "xray" "Xray"
check_process "v2ray" "V2ray"
check_process "sing-box" "Sing-box"
check_process "ss-local" "Shadowsocks Local"
check_process "ss-redir" "Shadowsocks Redir"
check_process "ssr-local" "ShadowsocksR Local"
check_process "ssr-redir" "ShadowsocksR Redir"
check_process "trojan" "Trojan"
check_process "hysteria" "Hysteria"
check_process "naiveproxy" "NaiveProxy"

# 6. Transparent Proxy Rules (nftables)
print_header "6. 透明代理规则 (nftables)"

if command -v nft >/dev/null 2>&1; then
    print_success "nftables 已安装"

    # Check if passwall chains exist
    if nft list ruleset 2>/dev/null | grep -q "chain passwall"; then
        print_success "Passwall nftables 链已创建"

        echo ""
        echo "Passwall 相关链:"
        nft list ruleset 2>/dev/null | grep -E "(chain passwall|dstnat|mangle)" | head -20

        echo ""
        echo "NAT 规则数量:"
        nft list ruleset 2>/dev/null | grep -c "passwall" || echo "0"
    else
        print_error "未找到 Passwall nftables 链"
    fi
else
    print_error "nftables 未安装"
fi

# 7. Network Connectivity Test
print_header "7. 网络连接测试"

echo "测试直连..."
if ping -c 2 -W 2 114.114.114.114 >/dev/null 2>&1; then
    print_success "直连国内 DNS (114.114.114.114): 正常"
else
    print_error "直连国内 DNS (114.114.114.114): 失败"
fi

if ping -c 2 -W 2 8.8.8.8 >/dev/null 2>&1; then
    print_success "直连 Google DNS (8.8.8.8): 正常"
else
    print_warning "直连 Google DNS (8.8.8.8): 失败 (可能被墙)"
fi

echo ""
echo "测试 DNS 解析..."
TEST_DOMAINS="www.baidu.com www.google.com api.openai.com claude.ai"
for domain in $TEST_DOMAINS; do
    if nslookup "$domain" >/dev/null 2>&1; then
        IP=$(nslookup "$domain" 2>/dev/null | grep -A1 "Name:" | tail -1 | awk '{print $2}')
        print_success "DNS 解析 ${domain}: ${IP}"
    else
        print_error "DNS 解析 ${domain}: 失败"
    fi
done

# 8. Log Analysis
print_header "8. 日志分析"

if [ -f "$LOG_FILE" ]; then
    echo "日志文件: ${LOG_FILE}"
    echo "日志大小: $(du -h ${LOG_FILE} | awk '{print $1}')"
    echo ""
    echo "最近 20 条日志:"
    tail -20 "$LOG_FILE" 2>/dev/null || print_warning "无法读取日志"

    echo ""
    echo "错误和警告统计:"
    ERROR_COUNT=$(grep -i "error\|错误\|失败" "$LOG_FILE" 2>/dev/null | wc -l)
    WARN_COUNT=$(grep -i "warn\|warning\|警告" "$LOG_FILE" 2>/dev/null | wc -l)
    echo "错误数量: ${ERROR_COUNT}"
    echo "警告数量: ${WARN_COUNT}"

    if [ "$ERROR_COUNT" -gt 0 ]; then
        echo ""
        echo "最近 5 条错误:"
        grep -i "error\|错误\|失败" "$LOG_FILE" 2>/dev/null | tail -5
    fi
else
    print_warning "日志文件不存在: ${LOG_FILE}"
fi

# 9. Port Listening Status
print_header "9. 端口监听状态"

echo "Passwall 相关端口:"
netstat -tlnp 2>/dev/null | grep -E "xray|v2ray|sing-box|ss-|ssr-|trojan|hysteria|naive|dns" || echo "未找到监听端口"

# 10. Configuration Files
print_header "10. 配置文件状态"

check_file() {
    local file=$1
    local desc=$2
    if [ -f "$file" ]; then
        print_success "${desc}: 存在 ($(du -h ${file} | awk '{print $1}'))"
    else
        print_error "${desc}: 不存在"
    fi
}

check_file "/tmp/etc/${CONFIG}/xray/config.json" "Xray 配置"
check_file "/tmp/etc/${CONFIG}/sing-box/config.json" "Sing-box 配置"
check_file "/usr/share/v2ray/geosite.dat" "Geosite 数据"
check_file "/usr/share/v2ray/geoip.dat" "GeoIP 数据"
check_file "/tmp/etc/${CONFIG}/rule.nft" "nftables 规则"

# 11. Xray/Sing-box Specific Checks
print_header "11. Xray/Sing-box 分流配置检查"

if [ -f "/tmp/etc/${CONFIG}/xray/config.json" ]; then
    echo "Xray 配置文件内容:"
    cat "/tmp/etc/${CONFIG}/xray/config.json" 2>/dev/null | head -50
    echo "..."
fi

if [ -f "/tmp/etc/${CONFIG}/sing-box/config.json" ]; then
    echo "Sing-box 配置文件内容:"
    cat "/tmp/etc/${CONFIG}/sing-box/config.json" 2>/dev/null | head -50
    echo "..."
fi

# Check if using geosite/geoip
if pgrep xray >/dev/null 2>&1; then
    if ps | grep xray | grep -q "geosite\|geoip"; then
        print_success "Xray 使用了 geosite/geoip 规则"
    else
        print_warning "Xray 可能未使用 geosite/geoip 规则"
    fi
fi

# 12. Specific Domain Test (ChatGPT, Claude)
print_header "12. 特定域名测试"

SPECIAL_DOMAINS="chat.openai.com api.openai.com claude.ai api.anthropic.com"
for domain in $SPECIAL_DOMAINS; do
    echo ""
    echo "测试: ${domain}"
    if nslookup "$domain" >/dev/null 2>&1; then
        IP=$(nslookup "$domain" 2>/dev/null | grep -A1 "Name:" | tail -1 | awk '{print $2}')
        print_success "DNS 解析: ${IP}"

        # Try to connect
        if timeout 3 nc -zw2 "$IP" 443 2>/dev/null; then
            print_success "443 端口连接: 成功"
        else
            print_warning "443 端口连接: 失败或超时"
        fi
    else
        print_error "DNS 解析: 失败"
    fi
done

# 13. Summary and Recommendations
print_header "13. 诊断总结和建议"

echo ""
echo "常见问题检查:"
echo ""

# Check 1: Xray shunt mode
if [ "$PROXY_MODE" = "chnroute" ] || [ "$PROXY_MODE" = "gfwlist" ]; then
    if [ ! -f "/usr/share/v2ray/geosite.dat" ] || [ ! -f "/usr/share/v2ray/geoip.dat" ]; then
        print_error "分流模式需要 geosite.dat 和 geoip.dat 文件"
        echo "  解决方法: 安装 v2ray-geodata 包或在 Passwall 规则更新中下载"
    fi
fi

# Check 2: DNS issues
if ! pgrep smartdns >/dev/null 2>&1 && ! pgrep chinadns-ng >/dev/null 2>&1; then
    print_warning "SmartDNS 和 ChinaDNS-NG 都未运行"
    echo "  建议: 检查 DNS 模式配置,确保 DNS 服务正常启动"
fi

# Check 3: No proxy process running
if ! pgrep -f "xray\|v2ray\|sing-box\|ss-\|ssr-\|trojan" >/dev/null 2>&1; then
    print_error "未检测到任何代理进程运行"
    echo "  解决方法: 检查节点配置,查看日志了解启动失败原因"
fi

# Check 4: nftables rules
if ! nft list ruleset 2>/dev/null | grep -q "chain passwall"; then
    print_error "nftables 规则未生成"
    echo "  解决方法: 重启 Passwall 服务,检查防火墙配置"
fi

echo ""
print_header "诊断完成"
echo ""
echo "如需详细配置信息,请运行:"
echo "  uci show ${CONFIG} > /tmp/passwall-config.txt"
echo ""
echo "如需导出完整日志:"
echo "  cat ${LOG_FILE} > /tmp/passwall-full.log"
echo ""
