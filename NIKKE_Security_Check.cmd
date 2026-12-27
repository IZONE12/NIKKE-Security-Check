@echo off
setlocal DisableDelayedExpansion
set "NIKKE_CHECK_FILE=%~f0"
pushd "%SystemRoot%\System32" || exit /b 1
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -Command "$ErrorActionPreference='Stop'; $src=[IO.File]::ReadAllText($env:NIKKE_CHECK_FILE); & ([scriptblock]::Create(($src -split '::POWERSHELL_BODY::',3)[2]))"
set "rc=%errorlevel%"
popd
echo.
pause
exit /b %rc%
::POWERSHELL_BODY::
# NIKKE community check 1.1.0-beta.1 / Windows PowerShell 5.1
# https://gist.github.com/MotherSphere/0639d6dcbf40e2f522710e5e6c12653f
$ErrorActionPreference='Stop'
$names=@('nikkelauncher.com','www.nikkelauncher.com','cache.nikkelauncher.com')
$tag=' # NIKKE-FMK-v1'
$codec=[Text.Encoding]::GetEncoding(28591)
$nl=[Environment]::NewLine
$hostsPath=Join-Path ([Environment]::SystemDirectory) 'drivers\etc\hosts'
function Get-Entries($text,$domain){
    if($text.StartsWith($codec.GetString([byte[]](239,187,191)))){$text=$text.Substring(3)}
    foreach($line in ($text -split '\r?\n')){
        $a=($line -split '#')[0].Trim() -split '\s+'
        if($a.Length -gt 1){
            foreach($token in $a[1..($a.Length-1)]){if($token.TrimEnd('.') -eq $domain){$a[0]}}
        }
    }
}
function Plan($text){
    if($text.Length -gt 4194304){throw "hosts 파일이 너무 커서 작업을 중단했습니다."}
    if($text.Contains([string][char]0)){throw '지원하지 않는 hosts 인코딩입니다. 변경을 중단합니다.'}
    $out=$text
    foreach($d in $names){
        $row="0.0.0.0 $d$tag"
            $ips=@(Get-Entries $text $d)
            if(@($ips -ne '0.0.0.0').Count){throw "기존 설정과 충돌합니다. 변경하지 않았습니다. $d"}
            if(!$ips.Count){
                if($out.Length -and !$out.EndsWith([string][char]10)){$out+=$nl}
                $out+=$row+$nl
            }
    }
    return $out
}
function Save-Hosts($path,$before,$after){
    if([string]::Equals($before,$after)){return}
    $stamp=Get-Date -Format 'yyyyMMdd-HHmmss-fff'
    $bak="$path.nikke-$stamp.bak"
    $tmp="$path.nikke-$stamp.tmp"
    if((Get-Item -LiteralPath $path -Force).Attributes -band [IO.FileAttributes]::ReparsePoint){throw '연결된 hosts 파일은 수정하지 않습니다.'}
    [IO.File]::Copy($path,$bak,$false)
    if($codec.GetString([IO.File]::ReadAllBytes($bak)) -cne $before){throw '원본이 바뀌었습니다. 다시 점검해 주세요.'}
    Write-Host "백업 위치  $bak"
    $stream=[IO.File]::Open($tmp,'CreateNew','Write','None')
    try{
        try{
            $bytes=$codec.GetBytes($after)
            $stream.Write($bytes,0,$bytes.Length)
            $stream.Flush()
        }finally{$stream.Dispose()}
        if($codec.GetString([IO.File]::ReadAllBytes($path)) -cne $before){throw '다른 프로그램이 hosts를 변경했습니다. 중단합니다.'}
        [IO.File]::Replace($tmp,$path,$bak+".previous")
        [IO.File]::Delete($bak+".previous")
    }finally{if([IO.File]::Exists($tmp)){[IO.File]::Delete($tmp)}}
    if($codec.GetString([IO.File]::ReadAllBytes($path)) -cne $after){throw '저장 결과를 확인할 수 없습니다. 백업을 확인하세요.'}
}
function Check-Ini($file){
    try{
        if([IO.File]::GetAttributes([IO.Path]::GetDirectoryName($file)) -band [IO.FileAttributes]::ReparsePoint){return '연결 폴더 수동 확인 필요'}
        if(![IO.File]::Exists($file)){return '파일 없음 또는 접근 불가'}
        if([IO.File]::GetAttributes($file) -band [IO.FileAttributes]::ReparsePoint){return '연결 파일 수동 확인 필요'}
        if((Get-Item -LiteralPath $file -Force).Length -gt 2MB){return '파일 크기 확인 필요'}
        $s=[IO.File]::ReadAllText($file)
        if([string]::IsNullOrWhiteSpace($s)){return '파일 비어 있음'}
        foreach($line in ($s -split '\r?\n')){
            if(($line -split '[;#]')[0] -match '(?<![\w.-])www\.nikkelauncher\.com(?![\w.-])'){return '항목 확인'}
        }
        return '설정 항목 미발견'
    }catch{return '파일 읽기 실패'}
}
function Find-Launchers {
    foreach($disk in [IO.DriveInfo]::GetDrives()){
        if($disk.DriveType -ne 'Fixed' -or !$disk.IsReady){continue}
        Write-Host "$($disk.Name) 검색 중... 접근할 수 없는 폴더와 연결 폴더는 건너뜁니다." -ForegroundColor Cyan
        $stack=New-Object 'System.Collections.Generic.Stack[string]'
        $stack.Push($disk.Name)
        while($stack.Count){
            $dir=$stack.Pop()
            try{
                if([IO.File]::GetAttributes($dir) -band [IO.FileAttributes]::ReparsePoint){continue}
                if([IO.Path]::GetFileName($dir) -eq 'Launcher'){
                    $ini=Join-Path $dir 'intl_service\redirecturl.ini'
                    if([IO.File]::Exists((Join-Path $dir 'nikke_launcher.exe')) -or [IO.Directory]::Exists((Join-Path $dir 'intl_service'))){
                        $ini
                    }
                }
                foreach($sub in [IO.Directory]::EnumerateDirectories($dir)){
                    try{
                        if(!([IO.File]::GetAttributes($sub) -band [IO.FileAttributes]::ReparsePoint)){$stack.Push($sub)}
                    }catch{continue}
                }
            }catch{continue}
        }
    }
}
function Run-Check {
    Write-Host '니케 PC  |  비공식 예방 점검 1.1.0-beta.1' -ForegroundColor Cyan
    Write-Host '먼저 니케 및 런처를 종료하세요. 게임 파일은 수정하지 않습니다.'
    Write-Host '전체 PC 안전이나 악성코드 감염 여부를 판정하지 않습니다.'
    if(Get-Process -Name nikke_launcher,NIKKE -ErrorAction SilentlyContinue){
        throw '니케 게임과 런처를 종료한 다음 다시 실행해 주세요.'
    }
    $before=$codec.GetString([IO.File]::ReadAllBytes($hostsPath))
    $after=$before
    try{$after=Plan $before}catch{Write-Host "[변경 보류] $($_.Exception.Message)" -ForegroundColor Yellow}
    if(![string]::Equals($before,$after)){
        Write-Host '다음 주소 중 빠진 항목만 Windows hosts에 0.0.0.0으로 추가할 수 있습니다.'
        foreach($d in $names){if(!@(Get-Entries $before $d).Count){Write-Host "  $d"}}
        Write-Host '변경 전 원본을 백업하고 저장 후 Windows DNS 캐시를 비웁니다.'
        $id=[Security.Principal.WindowsIdentity]::GetCurrent()
        $admin=([Security.Principal.WindowsPrincipal]$id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
        if(!$admin){Write-Host '변경하려면 관리자 권한이 필요합니다. 새 창에서도 내용을 확인하고 Y를 입력하세요.'}
        if((Read-Host '차단 추가는 Y 후 Enter / 점검만 하려면 Enter') -eq 'Y'){
            if(!$admin){
                if($env:NIKKE_CHECK_FILE -match '[%&|<>^!]' -or $env:NIKKE_CHECK_FILE -notmatch '^[A-Za-z]:'){
                    throw '로컬 드라이브의 특수문자 없는 폴더에서 실행해 주세요.'
                }
                Start-Process -FilePath $env:NIKKE_CHECK_FILE -Verb RunAs -ErrorAction Stop
                Write-Host '새 창에서 계속 진행하세요. 이 창은 닫아도 됩니다.'
                return
            }
            Save-Hosts $hostsPath $before $after
            Write-Host 'hosts 저장 완료'
            & (Join-Path ([Environment]::SystemDirectory) 'ipconfig.exe') /flushdns | Out-Null
            if($LASTEXITCODE -ne 0){Write-Host 'DNS 초기화 실패. 재부팅 후 다시 확인하세요.' -ForegroundColor Yellow}
        }else{Write-Host '설정 변경 없이 점검합니다.'}
    }else{Write-Host '설정 변경 없음'}
    $current=$codec.GetString([IO.File]::ReadAllBytes($hostsPath))
    $ok=0
    foreach($d in $names){
        $ips=@(Get-Entries $current $d)
        $state='hosts 항목 없음'
        if($ips.Count){
            $state='기존 주소 확인 필요'
            if(!@($ips -ne '0.0.0.0').Count){
                $state='hosts 차단 있음 / DNS 캐시 미확인'
                try{
                    $a=@(Resolve-DnsName -Name $d -Type A -CacheOnly -ErrorAction Stop | Where-Object {$_.IPAddress} | ForEach-Object {$_.IPAddress})
                    if($a.Count -and !@($a -ne '0.0.0.0').Count){$ok++;$state='차단 확인'}
                }catch{}
            }
        }
        Write-Host "[$state] $d"
    }
    Write-Host '공유 전 표시된 파일 경로와 개인 정보를 가리세요.'
    $found=0
    $bad=0
    Find-Launchers | ForEach-Object {
        $found++
        $result=Check-Ini $_
        if($result -ne '항목 확인'){$bad++}
        $shown=$_
        if($env:USERPROFILE){$shown=$shown.Replace($env:USERPROFILE,'[사용자 폴더]')}
        Write-Host "후보 $found  $result  $shown"
    }
    Write-Host "최종 결과  |  차단 $ok/3  |  런처 후보 $found  |  설정 확인 필요 $bad"
    if(!$found){Write-Host '설치 경로를 찾지 못했습니다. 수동 확인이 필요합니다.' -ForegroundColor Yellow}
    if($bad){Write-Host '런처 실행을 보류하고 해당 경로의 설정 파일을 확인하세요.' -ForegroundColor Red}
    if($ok -ne 3){Write-Host '차단 확인 미완료. 위 주소별 결과를 확인하세요.' -ForegroundColor Yellow}
    if($found -and !$bad -and $ok -eq 3){Write-Host '발견된 설정 항목과 IPv4 차단 확인 완료' -ForegroundColor Green}
    Write-Host '악성코드 감염이나 전체 PC 안전 여부를 판정하지 않습니다.'
}
try{Run-Check}catch{Write-Host "[중단] $($_.Exception.Message)" -ForegroundColor Red;Write-Host '보안 기능을 끄지 말고 원인을 확인하세요. 재실행 시 Enter로 변경 없이 점검할 수 있습니다.'}
