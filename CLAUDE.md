# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

**OpenWrt Passwall** is a comprehensive proxy/tunneling LuCI application for OpenWrt routers. It provides transparent proxy capabilities with support for multiple proxy protocols (Xray, Sing-box, Shadowsocks variants, Trojan, Hysteria, etc.), web-based management, node subscription management, and traffic routing control.

## Important Notes

### Sing-box Rule Set Requirement
As of version 25.3.9, Sing-box traffic routing requires Geoview to generate rule sets from Geofiles (since Sing-box 1.12.0 removed Geo support). **Sing-box traffic routing will not work without Geoview installed.**

### Installation Methods
There are two methods to integrate the latest code into OpenWrt builds:

**Method 1** - Add to `feeds.conf.default` before running `./scripts/feeds update -a`:
```
src-git passwall_packages https://github.com/xiaorouji/openwrt-passwall-packages.git;main
src-git passwall_luci https://github.com/xiaorouji/openwrt-passwall.git;main
```

**Method 2** - After `./scripts/feeds install -a`, run:
```bash
# Remove core libraries from OpenWrt feeds
rm -rf feeds/packages/net/{xray-core,v2ray-geodata,sing-box,chinadns-ng,dns2socks,hysteria,ipt2sockets,microsocks,naiveproxy,shadowsocks-libev,shadowsocks-rust,shadowsocksr-libev,simple-obfs,tcping,trojan-plus,tuic-client,v2ray-plugin,xray-plugin,geoview,shadow-tls}
git clone https://github.com/xiaorouji/openwrt-passwall-packages package/passwall-packages

# Remove outdated LuCI version
rm -rf feeds/luci/applications/luci-app-passwall
git clone https://github.com/xiaorouji/openwrt-passwall package/passwall-luci
```

## Build System

### Building the Package

**With OpenWrt SDK:**
1. Download and extract the OpenWrt SDK for your target platform
2. Configure feeds (see Installation Methods above)
3. Update and install feeds: `./scripts/feeds update -a && ./scripts/feeds install -a`
4. Configure build options:
   ```bash
   echo "CONFIG_PACKAGE_luci-app-passwall=m" >> .config
   make defconfig
   ```
5. Compile: `make package/luci-app-passwall/{clean,compile} -j$(nproc) V=s`

**Package Configuration:**
The Makefile (`luci-app-passwall/Makefile`) supports extensive build-time feature selection:
- Transparent proxy modes: Iptables/Nftables
- Proxy protocols: Xray, Sing-box, Shadowsocks (Libev/Rust), ShadowsocksR, Trojan, Hysteria, Tuic, NaiveProxy
- Optional components: Haproxy, Geoview, V2ray-Geodata, plugins (Simple-Obfs, V2ray-Plugin, Xray-Plugin, Shadow-TLS)

### Automated Compilation

GitHub Actions workflows automatically compile packages for multiple architectures (x86_64, ARM variants, MIPS variants) for both stable releases (24.10.4/ipk) and snapshots (apk). The workflow is triggered on version changes detected in the Makefile.

## Architecture

### Directory Structure

```
luci-app-passwall/
├── luasrc/                      # Lua source code
│   ├── controller/passwall.lua  # Main web controller (100+ API endpoints)
│   ├── model/cbi/passwall/      # Configuration forms (UCI CBI)
│   │   ├── client/              # Client-side configurations
│   │   │   ├── type/            # Protocol-specific configs
│   │   │   ├── global.lua       # Global settings
│   │   │   ├── node_list.lua    # Node management
│   │   │   ├── rule*.lua        # Traffic routing rules
│   │   │   └── acl.lua          # Access control lists
│   │   └── server/              # Server-side configurations
│   ├── passwall/                # Core API module
│   │   ├── api.lua              # Utility functions
│   │   └── util_*.lua           # Protocol-specific utilities
│   └── view/                    # HTML templates
├── root/                        # System integration files
│   ├── etc/
│   │   ├── init.d/passwall      # Service init script
│   │   └── config/passwall      # UCI configuration template
│   └── usr/share/passwall/      # Application scripts
│       ├── app.sh               # Main application logic
│       ├── iptables.sh          # Iptables transparent proxy
│       ├── nftables.sh          # Nftables transparent proxy
│       ├── monitor.sh           # Service monitoring
│       ├── helper_smartdns.sh   # SmartDNS integration
│       └── rules/               # Traffic routing rules
├── Makefile                     # OpenWrt package build configuration
└── po/                          # Internationalization files
```

### Key Components

**Service Management** (`root/etc/init.d/passwall`):
- OpenWrt procd init script (START=99, STOP=15)
- Implements locking mechanism to prevent concurrent execution
- Delegates to `/usr/share/passwall/app.sh` for all operations
- Supports boot-time delayed start

**Core Application** (`root/usr/share/passwall/app.sh`):
- Main service orchestration logic
- UCI configuration parsing and validation
- Node management and selection
- Process lifecycle management for proxy backends
- Integration with DNS resolvers (SmartDNS, ChinaDNS-ng, DNS2SOCKS)

**Web Interface** (`luasrc/controller/passwall.lua`):
- RESTful API endpoints for configuration management
- Node connectivity testing
- Subscription updates
- Rule updates
- Service status and logging

**Transparent Proxy Implementation**:
- `iptables.sh`: Legacy iptables-based transparent proxy with ipset support
- `nftables.sh`: Modern nftables-based transparent proxy
- Both support multiple proxy modes: global, game, gfwlist, chnroute, return, ACL-based routing

**Protocol Utilities** (`luasrc/passwall/util_*.lua`):
- Protocol-specific configuration generators
- Each protocol has dedicated utilities: `util_xray.lua`, `util_sing-box.lua`, `util_shadowsocks.lua`, etc.
- Generate JSON/config files from UCI settings

### Configuration Management

**UCI-based configuration** (`/etc/config/passwall`):
- `@global[0]`: Global settings (enabled, TCP/UDP nodes, proxy mode, DNS settings)
- `@global_haproxy[0]`: Load balancing configuration
- `@global_delay[0]`: Boot delay settings
- `@global_rules[0]`: Rule management (subscriptions, auto-update)
- `@global_subscribe[*]`: Subscription sources
- `@nodes[*]`: Individual proxy node configurations
- `@acl_rule[*]`: Access control lists per-device
- `@shunt_rules[*]`: Traffic shunt rules

**Configuration files** (`/usr/share/passwall/rules/`):
- `direct_host`, `direct_ip`: Direct connection rules
- `proxy_host`, `proxy_ip`: Proxy routing rules
- `block_host`, `block_ip`: Blocked domains/IPs
- `lanlist_ipv4`, `lanlist_ipv6`: LAN network lists
- `domains_excluded`: Excluded domains
- `*.nft`: Generated nftables rule files

## Development Guidelines

### Working with LuCI CBI Models

CBI (Configuration Binding Interface) files in `luasrc/model/cbi/passwall/` define the web interface forms. Each file represents a configuration page:
- Use UCI option types: `Value`, `ListValue`, `DynamicList`, `Flag`, etc.
- Set dependencies with `:depends()` to show/hide options conditionally
- Use `rmempty=false` for required fields
- Implement validation with `:validate()` functions

### Protocol Support

When adding a new proxy protocol:
1. Create protocol-specific utility in `luasrc/passwall/util_PROTOCOL.lua`
2. Implement configuration generator function (usually `gen_config()`)
3. Add protocol type to node configuration forms in `luasrc/model/cbi/passwall/client/type/`
4. Update `app.sh` to handle the new protocol in node startup logic
5. Add build option to `Makefile` (CONFIG_PACKAGE_luci-app-passwall_INCLUDE_*)
6. Test with both iptables and nftables transparent proxy modes

### Working with Shell Scripts

The shell scripts in `root/usr/share/passwall/` follow these patterns:
- Source `/lib/functions.sh` and `/lib/functions/service.sh` for OpenWrt utilities
- Use UCI commands: `uci -q get/set/show/commit`
- Log with `echolog()` function to `/tmp/log/passwall.log`
- Helper functions in `app.sh`: `config_n_get()`, `config_t_get()`, `get_host_ip()`, etc.

### Testing Changes

1. **Build testing**: Use OpenWrt SDK to compile the package
2. **Runtime testing**: Deploy to OpenWrt router and test:
   - Service start/stop/restart: `/etc/init.d/passwall {start|stop|restart}`
   - Check logs: `tail -f /tmp/log/passwall.log`
   - Verify transparent proxy: Check iptables/nftables rules
   - Test connectivity through proxy nodes
3. **Web UI testing**: Access LuCI interface at System → PassWall

### Common Development Commands

```bash
# Build the package with OpenWrt SDK
make package/luci-app-passwall/{clean,compile} -j$(nproc) V=s

# Service management on router
/etc/init.d/passwall start
/etc/init.d/passwall stop
/etc/init.d/passwall restart

# View service logs
tail -f /tmp/log/passwall.log

# Check UCI configuration
uci show passwall

# Check running processes
ps | grep -E 'xray|sing-box|ss-|ssr-|trojan|hysteria'

# Check transparent proxy rules (iptables)
iptables -t nat -L -n -v
iptables -t mangle -L -n -v

# Check transparent proxy rules (nftables)
nft list ruleset | grep -A 50 "chain passwall"

# Manual service operations
/usr/share/passwall/app.sh start
/usr/share/passwall/app.sh stop
```

### File Modification Guidelines

- **LuCI files** (`luasrc/`): Lua code, use 2-space or tab indentation
- **Shell scripts** (`root/usr/share/passwall/*.sh`): Bash/POSIX shell, use tabs
- **Makefile**: Follow OpenWrt package conventions
- **UCI config templates** (`root/etc/config/`): Follow UCI syntax
- Always test changes on an OpenWrt environment before committing

### Versioning

Version is defined in `luci-app-passwall/Makefile`:
- `PKG_VERSION`: Major version (format: YY.MM.DD)
- `PKG_RELEASE`: Release number
- Full version: `${PKG_VERSION}-${PKG_RELEASE}`
- GitHub Actions automatically creates releases when version changes
