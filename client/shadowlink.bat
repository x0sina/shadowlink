@echo off
chcp 65001 >nul
echo [0m
echo [31m                                                  				[0m
echo [31m    ▄▄▄▄▄    ▄  █ ██   ██▄   ████▄   ▄ ▄   █    ▄█    ▄   █  █▀ [0m
echo [31m   █     ▀▄ █   █ █ █  █  █  █   █  █   █  █    ██     █  █▄█   [0m
echo [31m ▄  ▀▀▀▀▄   ██▀▀█ █▄▄█ █   █ █   █ █ ▄   █ █    ██ ██   █ █▀▄   [0m
echo [31m  ▀▄▄▄▄▀    █   █ █  █ █  █  ▀████ █  █  █ ███▄ ▐█ █ █  █ █  █  [0m
echo [31m               █     █ ███▀         █ █ █      ▀ ▐ █  █ █   █   [0m
echo [31m              ▀     █                ▀ ▀           █   ██  ▀    [0m
echo [31m                   ▀           [96mV2
echo [0m
setlocal enabledelayedexpansion
echo;
echo Fetching system network information

:: Function to get system network adapters and their IPs
call :get_system_adapters

:: Check if "env" file exists and compare entries
if exist env (
    call :check_env_file
)

:: Ask user to select adapters if entries do not match
:select_adapters
set count=0

:: Run PowerShell command to get sorted network adapters by name
for /f "tokens=*" %%A in ('powershell -Command "Get-NetAdapter | Sort-Object Name | Select-Object -ExpandProperty Name"') do (
    set /a count+=1
    set "nic[!count!]=%%A"
)

if %count%==0 (
    echo No network adapters found.
    exit /b
)

:: Ask user to select "Starlink" adapter
echo.
echo Select the network adapter for "[33mStarlink[0m":
echo;
for /l %%i in (1,1,%count%) do (
    echo %%i. !nic[%%i]!
)
echo;
set /p choice="Choose an option: "

:validate_starlink
if not defined nic[%choice%] (
    echo Invalid selection. Please enter a valid number from the list above.
    set /p choice="Choose an option: "
    goto validate_starlink
)
set "starlink_adapter=!nic[%choice%]!"
echo Starlink adapter selected: [96m!starlink_adapter![0m

:: Retrieve IPv4 address for Starlink adapter
for /f "tokens=*" %%B in ('powershell -Command "Get-NetIPAddress -InterfaceAlias '!starlink_adapter!' -AddressFamily IPv4 | Select-Object -ExpandProperty IPAddress"') do (
    set "starlink_ipv4=%%B"
)

if not defined starlink_ipv4 (
    echo Error: No IPv4 address found for [96m!starlink_adapter![0m..
    exit /b
)

echo Starlink IPv4 address: [96m!starlink_ipv4![0m

:: Ask user to select "Iran Internet" adapter
echo.
echo Select the network adapter for "[33mIran Internet[0m":
echo;
set /p choice="Choose an option: "

:validate_iran
if not defined nic[%choice%] (
    echo Invalid selection. Please enter a valid number from the list above.
    set /p choice="Choose an option: "
    goto validate_iran
)
set "iran_adapter=!nic[%choice%]!"
echo Iran Internet adapter selected: [96m!iran_adapter![0m

:: Retrieve IPv4 address for Iran Internet adapter
for /f "tokens=*" %%C in ('powershell -Command "Get-NetIPAddress -InterfaceAlias '!iran_adapter!' -AddressFamily IPv4 | Select-Object -ExpandProperty IPAddress"') do (
    set "iran_ipv4=%%C"
)

if not defined iran_ipv4 (
    echo Error: No IPv4 address found for !iran_adapter!..
    exit /b
)

echo Iran Internet IPv4 address: [96m!iran_ipv4![0m

:: Ask user to enter "Bridge Server" domain or IP address
:enter_bridge_server
echo.
set /p bridge_server="Enter "[33mBridge Server[0m" domain or IP address: "

:: Trim spaces and validate input
for /f "tokens=* delims= " %%X in ("!bridge_server!") do set "bridge_server=%%X"

if "!bridge_server!"=="" (
    echo Error: Bridge Server cannot be empty. Please enter a valid value.
    goto enter_bridge_server
)

:: Ask user to enter UUID
:enter_uuid
echo.
set /p uuid="Please enter the "[33mUUID[0m": "

:: Ask if user wants to hide Starlink IP (Warp)
:ask_hide_starlink
echo(
echo How do you want to route and hide [33mStarlink IP[0m traffic?
echo  1. Direct only ^(no hide^)
echo  2. Use WARP
echo  3. Use another server tunnel ^(VLESS TCP outbound^)
echo  4. Use both WARP and another server tunnel
set /p hide_choice="Choose an option (1 to 4): "

if "%hide_choice%"=="1" (
    set "use_warp=false"
    set "use_custom_tunnel=false"
) else if "%hide_choice%"=="2" (
    set "use_warp=true"
    set "use_custom_tunnel=false"
) else if "%hide_choice%"=="3" (
    set "use_warp=false"
    set "use_custom_tunnel=true"
) else if "%hide_choice%"=="4" (
    set "use_warp=true"
    set "use_custom_tunnel=true"
) else (
    echo Invalid selection. Please enter 1, 2, 3 or 4.
    goto ask_hide_starlink
)

if "%use_warp%"=="true" (
    if not exist "wgcf-account.toml" (
        echo Generating wgcf account
        wgcf register --accept-tos >nul 2>&1
        wgcf generate >nul 2>&1
    ) else (
        echo wgcf account found. Continuing
    )
)

if "%use_custom_tunnel%"=="true" (
    call :prompt_custom_tunnel
)

echo(
echo Which outbound should be default for reverse inbound traffic?
echo  1. Direct Starlink
if "%use_warp%"=="true" echo  2. WARP
if "%use_custom_tunnel%"=="true" echo  3. Custom VLESS tunnel

:ask_default_egress
set /p default_egress_choice="Choose default outbound: "
if "%default_egress_choice%"=="1" (
    set "default_egress_tag=starlink"
) else if "%default_egress_choice%"=="2" (
    if /i "%use_warp%"=="true" (
        set "default_egress_tag=warp"
    ) else (
        echo WARP is not enabled.
        goto ask_default_egress
    )
) else if "%default_egress_choice%"=="3" (
    if /i "%use_custom_tunnel%"=="true" (
        set "default_egress_tag=custom_tunnel"
    ) else (
        echo Custom tunnel is not enabled.
        goto ask_default_egress
    )
) else (
    echo Invalid selection.
    goto ask_default_egress
)

echo(
echo Optional routing rules ^(comma separated^):
echo - Domain examples: geosite:ir, domain:example.com, full:sub.example.com
echo - IP examples: geoip:ir, 1.1.1.0/24, 8.8.8.8
echo Leave empty to skip each group.

set /p route_direct_domains="Direct/Starlink domain rules: "
set /p route_direct_ips="Direct/Starlink IP rules: "

if "%use_custom_tunnel%"=="true" (
    set /p route_tunnel_domains="Custom tunnel domain rules: "
    set /p route_tunnel_ips="Custom tunnel IP rules: "
) else (
    set "route_tunnel_domains="
    set "route_tunnel_ips="
)

if "%use_warp%"=="true" (
    set /p route_warp_domains="WARP domain rules: "
    set /p route_warp_ips="WARP IP rules: "
) else (
    set "route_warp_domains="
    set "route_warp_ips="
)

:: If Warp is enabled, ensure wgcf-profile.conf exists (generate if needed) and extract keys
if "%use_warp%"=="true" (
    if not exist wgcf-profile.conf (
        echo wgcf-profile.conf not found, generating wgcf-profile.conf
        wgcf generate >nul 2>&1
    )

    if exist wgcf-profile.conf (
        for /f "usebackq tokens=1,* delims==" %%A in (`findstr /B "PrivateKey" wgcf-profile.conf`) do (
            set "warp_secretKey=%%B"
            for /f "tokens=* delims= " %%X in ("!warp_secretKey!") do set "warp_secretKey=%%X"
        )
        for /f "usebackq tokens=1,* delims==" %%A in (`findstr /B "PublicKey" wgcf-profile.conf`) do (
            set "warp_publicKey=%%B"
            for /f "tokens=* delims= " %%X in ("!warp_publicKey!") do set "warp_publicKey=%%X"
        )
    ) else (
        echo [31mError: wgcf-profile.conf not found and could not be generated; disabling Warp.[0m
        set "use_warp=false"
    )
)


:: Validate UUID (simple check for non-empty)
if "!uuid!"=="" (
    echo Please enter a valid UUID.
    goto enter_uuid
)

:: Save selections to "env" file
(
    echo starlink_nic=!starlink_adapter!
    echo starlink_ipv4=!starlink_ipv4!
    echo iran_internet_nic=!iran_adapter!
    echo iran_internet_ipv4=!iran_ipv4!
    echo bridge_server=!bridge_server!
    echo uuid=!uuid!
    echo default_egress_tag=!default_egress_tag!
    echo route_direct_domains=!route_direct_domains!
    echo route_direct_ips=!route_direct_ips!
    echo route_tunnel_domains=!route_tunnel_domains!
    echo route_tunnel_ips=!route_tunnel_ips!
    echo route_warp_domains=!route_warp_domains!
    echo route_warp_ips=!route_warp_ips!
    if "%use_custom_tunnel%"=="true" (
        echo custom_tunnel=yes
        echo custom_tunnel_server=!custom_tunnel_server!
        echo custom_tunnel_port=!custom_tunnel_port!
        echo custom_tunnel_uuid=!custom_tunnel_uuid!
    )
    if "%use_warp%"=="true" (
        echo warp=yes
        echo warp_private=!warp_secretKey!
        echo warp_public=!warp_publicKey!
    )
) > env

echo;
echo [96mSelections and IP addresses saved to "env" file.[0m
echo;
:: Ensure the env file is fully created before proceeding
timeout /t 2 >nul

:: Read values from the env file into variables, excluding NIC values
for /f "tokens=1,2 delims==" %%a in ('type env') do (
    set %%a=%%b
)

:: Restore Warp keys from env (needed for tunnel.json template)
if /i "%use_warp%"=="true" (
    set "warp_secretKey=%warp_private%"
    set "warp_publicKey=%warp_public%"
)

if "%use_warp%"=="true" (
    powershell -NoProfile -Command ^
      "$m = @{ 'starlink_ipv4'='%starlink_ipv4%'; 'iran_internet_ipv4'='%iran_internet_ipv4%'; 'bridge_server'='%bridge_server%'; 'uuid'='%uuid%'; 'warp_secretKey'='%warp_secretKey%'; 'warp_publicKey'='%warp_publicKey%' }; " ^
      "$txt = Get-Content -Raw 'sample_config_warp.json'; " ^
      "foreach($k in $m.Keys){ $pat = [regex]::Escape($k); $txt = [regex]::Replace($txt, $pat, $m[$k]) } ; " ^
      "[System.IO.File]::WriteAllText('tunnel.json', $txt, (New-Object System.Text.UTF8Encoding -ArgumentList $false))"

) else (
    powershell -NoProfile -Command ^
      "$m = @{ 'starlink_ipv4'='%starlink_ipv4%'; 'iran_internet_ipv4'='%iran_internet_ipv4%'; 'bridge_server'='%bridge_server%'; 'uuid'='%uuid%' }; " ^
      "$txt = Get-Content -Raw 'sample_config.json'; " ^
      "foreach($k in $m.Keys){ $pat = [regex]::Escape($k); $txt = [regex]::Replace($txt, $pat, $m[$k]) } ; " ^
      "[System.IO.File]::WriteAllText('tunnel.json', $txt, (New-Object System.Text.UTF8Encoding -ArgumentList $false))"

)

powershell -NoProfile -Command ^
  "$cfg = Get-Content -Raw 'tunnel.json' | ConvertFrom-Json; " ^
  "if('%use_custom_tunnel%' -eq 'true'){" ^
  "$cfg.outbounds += [PSCustomObject]@{tag='custom_tunnel'; protocol='vless'; sendThrough='%iran_internet_ipv4%'; settings=[PSCustomObject]@{vnext=@([PSCustomObject]@{address='%custom_tunnel_server%';port=[int]%custom_tunnel_port%;users=@([PSCustomObject]@{id='%custom_tunnel_uuid%';encryption='none';flow=''})})}; streamSettings=[PSCustomObject]@{network='tcp';security='none';tcpSettings=[PSCustomObject]@{header=[PSCustomObject]@{type='none'}}}}" ^
  "}; " ^
  "$baseRules = @($cfg.routing.rules[0],$cfg.routing.rules[1],$cfg.routing.rules[2],$cfg.routing.rules[3]); " ^
  "$newRules = @(); " ^
  "function Add-RouteRule([string]$domains,[string]$ips,[string]$tag){$d=@();$i=@();if($domains){$d=($domains -split ',').Trim()|?{$_};};if($ips){$i=($ips -split ',').Trim()|?{$_};};if($d.Count -eq 0 -and $i.Count -eq 0){return};$rule=[ordered]@{type='field';inboundTag=@('reverse-0');outboundTag=$tag};if($d.Count -gt 0){$rule.domain=$d};if($i.Count -gt 0){$rule.ip=$i};$script:newRules += [pscustomobject]$rule}; " ^
  "Add-RouteRule '%route_direct_domains%' '%route_direct_ips%' 'starlink'; " ^
  "if('%use_custom_tunnel%' -eq 'true'){ Add-RouteRule '%route_tunnel_domains%' '%route_tunnel_ips%' 'custom_tunnel' }; " ^
  "if('%use_warp%' -eq 'true'){ Add-RouteRule '%route_warp_domains%' '%route_warp_ips%' 'warp' }; " ^
  "$newRules += [pscustomobject]@{type='field';inboundTag=@('reverse-0');outboundTag='%default_egress_tag%'}; " ^
  "$cfg.routing.rules = @($baseRules + $newRules); " ^
  "[System.IO.File]::WriteAllText('tunnel.json', (($cfg | ConvertTo-Json -Depth 30)), (New-Object System.Text.UTF8Encoding -ArgumentList $false))"

:: Check if tunnel.json exists, then run Xray
if exist tunnel.json (
	echo Launching [31mShadowlink[0m Tunnel:
	echo;
    xray run -c tunnel.json
) else (
    echo tunnel.json not found.
)

goto :eof


:prompt_custom_tunnel
echo(
:enter_custom_tunnel_server
set /p custom_tunnel_server="Enter custom tunnel server domain or IP: "
for /f "tokens=* delims= " %%X in ("!custom_tunnel_server!") do set "custom_tunnel_server=%%X"
if "!custom_tunnel_server!"=="" (
    echo Custom tunnel server cannot be empty.
    goto enter_custom_tunnel_server
)

:enter_custom_tunnel_port
set /p custom_tunnel_port="Enter custom tunnel server port ^(default 443^): "
if "!custom_tunnel_port!"=="" set "custom_tunnel_port=443"
echo !custom_tunnel_port!| findstr /r "^[0-9][0-9]*$" >nul || (
    echo Invalid port. Please enter numeric value.
    goto enter_custom_tunnel_port
)

:enter_custom_tunnel_uuid
set /p custom_tunnel_uuid="Enter UUID for custom tunnel outbound: "
for /f "tokens=* delims= " %%X in ("!custom_tunnel_uuid!") do set "custom_tunnel_uuid=%%X"
if "!custom_tunnel_uuid!"=="" (
    echo UUID cannot be empty.
    goto enter_custom_tunnel_uuid
)
exit /b


:: Function to get system network adapters and their IPs
:get_system_adapters
set "system_adapters="

for /f "tokens=*" %%A in ('powershell -Command "Get-NetAdapter | Sort-Object Name | Select-Object -ExpandProperty Name"') do (
    set "system_nic=%%A"

    for /f "tokens=*" %%B in ('powershell -Command "Get-NetIPAddress -InterfaceAlias '%%A' -AddressFamily IPv4 | Select-Object -ExpandProperty IPAddress"') do (
        set "system_ipv4=%%B"
        set "system_adapters=!system_adapters!!system_nic!-!system_ipv4! "
    )
)
echo [32m DONE! [0m
echo;
goto :eof

:: Function to check if the env entries match the system's adapters and IPs
:check_env_file
setlocal enabledelayedexpansion

:: Read the "env" file
for /f "tokens=1,* delims==" %%i in (env) do (
    if "%%i"=="starlink_nic" set "env_starlink_nic=%%j"
    if "%%i"=="starlink_ipv4" set "env_starlink_ipv4=%%j"
    if "%%i"=="iran_internet_nic" set "env_iran_nic=%%j"
    if "%%i"=="iran_internet_ipv4" set "env_iran_ipv4=%%j"
    if "%%i"=="bridge_server" set "env_bridge_server=%%j"
    if "%%i"=="uuid" set "env_uuid=%%j"
    if "%%i"=="default_egress_tag" set "env_default_egress_tag=%%j"
    if "%%i"=="route_direct_domains" set "env_route_direct_domains=%%j"
    if "%%i"=="route_direct_ips" set "env_route_direct_ips=%%j"
    if "%%i"=="route_tunnel_domains" set "env_route_tunnel_domains=%%j"
    if "%%i"=="route_tunnel_ips" set "env_route_tunnel_ips=%%j"
    if "%%i"=="route_warp_domains" set "env_route_warp_domains=%%j"
    if "%%i"=="route_warp_ips" set "env_route_warp_ips=%%j"
    if "%%i"=="custom_tunnel" set "env_custom_tunnel=%%j"
    if "%%i"=="custom_tunnel_server" set "env_custom_tunnel_server=%%j"
    if "%%i"=="custom_tunnel_port" set "env_custom_tunnel_port=%%j"
    if "%%i"=="custom_tunnel_uuid" set "env_custom_tunnel_uuid=%%j"
    if "%%i"=="warp" set "env_warp=%%j"
    if "%%i"=="warp_private" set "env_warp_private=%%j"
    if "%%i"=="warp_public" set "env_warp_public=%%j"
)

:: Trim spaces from all variables
for %%X in (
    env_starlink_nic env_starlink_ipv4
    env_iran_nic env_iran_ipv4
    env_bridge_server env_uuid
    env_default_egress_tag
    env_route_direct_domains env_route_direct_ips
    env_route_tunnel_domains env_route_tunnel_ips
    env_route_warp_domains env_route_warp_ips
    env_custom_tunnel env_custom_tunnel_server env_custom_tunnel_port env_custom_tunnel_uuid
    env_warp env_warp_private env_warp_public
) do (
    for /f "tokens=* delims= " %%Y in ("!%%X!") do set "%%X=%%Y"
)

:: Handle Warp logic
if /i "!env_warp!"=="yes" (
    if "!env_warp_private!"=="" (
        echo [31mWarp is enabled in env, but warp_private is missing.[0m
        endlocal
        goto select_adapters
    )
    if "!env_warp_public!"=="" (
        echo [31mWarp is enabled in env, but warp_public is missing.[0m
        endlocal
        goto select_adapters
    )
    set "use_warp=true"
    :: Verify WARP keys match wgcf-profile.conf
    if not exist wgcf-profile.conf (
        echo wgcf-profile.conf not found, generating...
        wgcf generate >nul 2>&1
    )

    if exist wgcf-profile.conf (
        :: Extract current PrivateKey
        for /f "usebackq tokens=1,* delims==" %%A in (`findstr /B "PrivateKey" wgcf-profile.conf`) do (
            set "current_private=%%B"
            for /f "tokens=* delims= " %%X in ("!current_private!") do set "current_private=%%X"
        )
        :: Extract current PublicKey
        for /f "usebackq tokens=1,* delims==" %%A in (`findstr /B "PublicKey" wgcf-profile.conf`) do (
            set "current_public=%%B"
            for /f "tokens=* delims= " %%X in ("!current_public!") do set "current_public=%%X"
        )

        :: Compare with env values
        if not "!env_warp_private!"=="!current_private!" (
            echo [31mWARP private key mismatch between env and wgcf-profile.conf.[0m
            endlocal
            goto select_adapters
        )
        if not "!env_warp_public!"=="!current_public!" (
            echo [31mWARP public key mismatch between env and wgcf-profile.conf.[0m
            endlocal
            goto select_adapters
        )
    ) else (
        echo [31mError: Could not create wgcf-profile.conf.[0m
        endlocal
        goto select_adapters
    )

) else (
    set "use_warp=false"
)

if /i "!env_custom_tunnel!"=="yes" (
    if "!env_custom_tunnel_server!"=="" (
        echo [31mCustom tunnel is enabled in env, but server is missing.[0m
        endlocal
        goto select_adapters
    )
    if "!env_custom_tunnel_uuid!"=="" (
        echo [31mCustom tunnel is enabled in env, but UUID is missing.[0m
        endlocal
        goto select_adapters
    )
    if "!env_custom_tunnel_port!"=="" set "env_custom_tunnel_port=443"
    set "use_custom_tunnel=true"
) else (
    set "use_custom_tunnel=false"
)

set "starlink_found=false"
set "iran_found=false"

:: Check if Starlink NIC and IP exist in the system
for %%A in (!system_adapters!) do (
    if "%%A"=="!env_starlink_nic!-!env_starlink_ipv4!" set "starlink_found=true"
)

:: Check if Iran Internet NIC and IP exist in the system
for %%A in (!system_adapters!) do (
    if "%%A"=="!env_iran_nic!-!env_iran_ipv4!" set "iran_found=true"
)

:: Ensure Bridge Server is not empty
if not defined env_bridge_server (
    echo [31mBridge Server entry is missing in the env file. Please enter it again.[0m
    endlocal
    goto select_adapters
)

if "!env_bridge_server!"=="" (
    echo [31mBridge Server entry is empty. Please enter it again.[0m
    endlocal
    goto select_adapters
)

:: Ensure UUID is not empty
if not defined env_uuid (
    echo [31mUUID entry is missing in the env file. Please enter it again.[0m
    endlocal
    goto select_adapters
)

:: If adapters mismatch, ask for re-selection
if not "!starlink_found!"=="true" (
    echo [31mStarlink NIC and IPv4 do not match. Please select again.[0m
    endlocal
    goto select_adapters
)

if not "!iran_found!"=="true" (
    echo [31mIran Internet NIC and IPv4 do not match. Please select again.[0m
    endlocal
    goto select_adapters
)

:: Everything matches, exit script
echo [32m Env file entries match the system's network adapters and IPs. [0m
echo;
:: Read values from the env file into variables, excluding NIC values
for /f "tokens=1,2 delims==" %%a in ('type env') do (
    set %%a=%%b
)

:: Restore Warp keys from env (needed for tunnel.json template)
if /i "%use_warp%"=="true" (
    set "warp_secretKey=%warp_private%"
    set "warp_publicKey=%warp_public%"
)

if not defined default_egress_tag set "default_egress_tag=starlink"

:: Use PowerShell to replace values
if "%use_warp%"=="true" (
    powershell -NoProfile -Command ^
      "$m = @{ 'starlink_ipv4'='%starlink_ipv4%'; 'iran_internet_ipv4'='%iran_internet_ipv4%'; 'bridge_server'='%bridge_server%'; 'uuid'='%uuid%'; 'warp_secretKey'='%warp_secretKey%'; 'warp_publicKey'='%warp_publicKey%' }; " ^
      "$txt = Get-Content -Raw 'sample_config_warp.json'; " ^
      "foreach($k in $m.Keys){ $pat = [regex]::Escape($k); $txt = [regex]::Replace($txt, $pat, $m[$k]) } ; " ^
      "[System.IO.File]::WriteAllText('tunnel.json', $txt, (New-Object System.Text.UTF8Encoding -ArgumentList $false))"
) else (
    powershell -NoProfile -Command ^
      "$m = @{ 'starlink_ipv4'='%starlink_ipv4%'; 'iran_internet_ipv4'='%iran_internet_ipv4%'; 'bridge_server'='%bridge_server%'; 'uuid'='%uuid%' }; " ^
      "$txt = Get-Content -Raw 'sample_config.json'; " ^
      "foreach($k in $m.Keys){ $pat = [regex]::Escape($k); $txt = [regex]::Replace($txt, $pat, $m[$k]) } ; " ^
      "[System.IO.File]::WriteAllText('tunnel.json', $txt, (New-Object System.Text.UTF8Encoding -ArgumentList $false))"

)

powershell -NoProfile -Command ^
  "$cfg = Get-Content -Raw 'tunnel.json' | ConvertFrom-Json; " ^
  "if('%use_custom_tunnel%' -eq 'true'){" ^
  "$cfg.outbounds += [PSCustomObject]@{tag='custom_tunnel'; protocol='vless'; sendThrough='%iran_internet_ipv4%'; settings=[PSCustomObject]@{vnext=@([PSCustomObject]@{address='%custom_tunnel_server%';port=[int]%custom_tunnel_port%;users=@([PSCustomObject]@{id='%custom_tunnel_uuid%';encryption='none';flow=''})})}; streamSettings=[PSCustomObject]@{network='tcp';security='none';tcpSettings=[PSCustomObject]@{header=[PSCustomObject]@{type='none'}}}}" ^
  "}; " ^
  "$baseRules = @($cfg.routing.rules[0],$cfg.routing.rules[1],$cfg.routing.rules[2],$cfg.routing.rules[3]); " ^
  "$newRules = @(); " ^
  "function Add-RouteRule([string]$domains,[string]$ips,[string]$tag){$d=@();$i=@();if($domains){$d=($domains -split ',').Trim()|?{$_};};if($ips){$i=($ips -split ',').Trim()|?{$_};};if($d.Count -eq 0 -and $i.Count -eq 0){return};$rule=[ordered]@{type='field';inboundTag=@('reverse-0');outboundTag=$tag};if($d.Count -gt 0){$rule.domain=$d};if($i.Count -gt 0){$rule.ip=$i};$script:newRules += [pscustomobject]$rule}; " ^
  "Add-RouteRule '%route_direct_domains%' '%route_direct_ips%' 'starlink'; " ^
  "if('%use_custom_tunnel%' -eq 'true'){ Add-RouteRule '%route_tunnel_domains%' '%route_tunnel_ips%' 'custom_tunnel' }; " ^
  "if('%use_warp%' -eq 'true'){ Add-RouteRule '%route_warp_domains%' '%route_warp_ips%' 'warp' }; " ^
  "$newRules += [pscustomobject]@{type='field';inboundTag=@('reverse-0');outboundTag='%default_egress_tag%'}; " ^
  "$cfg.routing.rules = @($baseRules + $newRules); " ^
  "[System.IO.File]::WriteAllText('tunnel.json', (($cfg | ConvertTo-Json -Depth 30)), (New-Object System.Text.UTF8Encoding -ArgumentList $false))"

if exist tunnel.json (
	echo Launching [31mShadowlink[0m Tunnel:
	echo;
    xray run -c tunnel.json
) else (
    echo tunnel.json not found.
)
echo Press any key to exit
pause >nul
endlocal
exit
