# lib/Updater.ps1: check GitHub releases/latest for UncleTyrone/Rebar and offer the release
# page / asset download. No third-party mirror. Functions only; ASCII.

function Get-RebarUpdateRepo { "UncleTyrone/Rebar" }

function Get-RebarUpdateUserAgent {
    $v = "0.0.0"
    try { $v = Get-RebarVersion } catch { }
    "Rebar-Launcher/$v (+https://github.com/UncleTyrone/Rebar)"
}

function ConvertTo-RebarSemVer([string]$Raw) {
    $t = ([string]$Raw).Trim()
    if ($t.StartsWith("v") -or $t.StartsWith("V")) { $t = $t.Substring(1) }
    $pre = ""
    $at = $t.IndexOf("-")
    if ($at -ge 0) { $pre = $t.Substring($at + 1); $t = $t.Substring(0, $at) }
    $parts = @($t -split '\.')
    if ($parts.Count -lt 1) { return $null }
    $major = 0; $minor = 0; $patch = 0
    if (-not [uint64]::TryParse($parts[0], [ref]$major)) { return $null }
    if ($parts.Count -ge 2 -and -not [uint64]::TryParse($parts[1], [ref]$minor)) { return $null }
    if ($parts.Count -ge 3 -and -not [uint64]::TryParse($parts[2], [ref]$patch)) { return $null }
    if ($parts.Count -gt 3) { return $null }
    [pscustomobject]@{ Major = $major; Minor = $minor; Patch = $patch; Pre = $pre; Raw = $Raw.Trim() }
}

function Compare-RebarSemVer($A, $B) {
    # Negative when A < B, 0 when equal, positive when A > B. Empty pre-release sorts after a pre.
    if ($null -eq $A -or $null -eq $B) { return 0 }
    foreach ($field in "Major", "Minor", "Patch") {
        $d = [int64]$A.$field - [int64]$B.$field
        if ($d -ne 0) { return [int]$d }
    }
    $ap = [string]$A.Pre; $bp = [string]$B.Pre
    if ($ap -eq "" -and $bp -eq "") { return 0 }
    if ($ap -eq "") { return 1 }
    if ($bp -eq "") { return -1 }
    [string]::CompareOrdinal($ap, $bp)
}

function Get-RebarReleaseAsset($Assets, [string]$Prefer) {
    # Prefer a FULL windows zip, else UPDATE, else any .zip that is not Source code.
    $list = @($Assets)
    if ($list.Count -eq 0) { return $null }
    $prefer = @($list | Where-Object { [string]$_.name -match $Prefer })
    if ($prefer.Count -gt 0) { return $prefer[0] }
    $full = @($list | Where-Object { [string]$_.name -match '(?i)FULL.*\.zip$|\.zip$' -and [string]$_.name -notmatch '(?i)source' })
    if ($full.Count -gt 0) {
        $named = @($full | Where-Object { [string]$_.name -match '(?i)FULL' })
        if ($named.Count -gt 0) { return $named[0] }
        return $full[0]
    }
    $null
}

function Get-RebarUpdateInfo {
    # Queries api.github.com/repos/UncleTyrone/Rebar/releases/latest. Never throws; Error is set on failure.
    param([string]$CurrentVersion = "")
    if ([string]$CurrentVersion -eq "") {
        try { $CurrentVersion = Get-RebarVersion } catch { $CurrentVersion = "0.0.0" }
    }
    $repo = Get-RebarUpdateRepo
    $url = "https://api.github.com/repos/$repo/releases/latest"
    $result = [pscustomobject]@{
        CurrentVersion = $CurrentVersion
        LatestVersion = ""
        UpdateAvailable = $false
        ReleaseName = ""
        ReleaseUrl = "https://github.com/$repo/releases/latest"
        Notes = ""
        AssetUrl = $null
        AssetSize = $null
        ChecksumsUrl = $null
        Source = "GitHub"
        Error = ""
    }
    try {
        $req = [System.Net.HttpWebRequest]::Create($url)
        $req.Method = "GET"
        $req.UserAgent = Get-RebarUpdateUserAgent
        $req.Accept = "application/vnd.github+json"
        $req.Timeout = 20000
        $req.AutomaticDecompression = [System.Net.DecompressionMethods]::GZip -bor [System.Net.DecompressionMethods]::Deflate
        $resp = $req.GetResponse()
        try {
            $reader = New-Object System.IO.StreamReader($resp.GetResponseStream())
            $json = $reader.ReadToEnd()
            $reader.Close()
        } finally { $resp.Close() }
        $rel = $json | ConvertFrom-Json
        $tag = [string]$rel.tag_name
        $result.LatestVersion = $tag.TrimStart("v", "V")
        if ([string]$rel.name -ne "") { $result.ReleaseName = [string]$rel.name } else { $result.ReleaseName = $tag }
        if ([string]$rel.html_url -ne "") { $result.ReleaseUrl = [string]$rel.html_url }
        if ($null -ne $rel.body) { $result.Notes = [string]$rel.body }
        $cur = ConvertTo-RebarSemVer $CurrentVersion
        $lat = ConvertTo-RebarSemVer $tag
        if ($null -ne $cur -and $null -ne $lat) {
            $result.UpdateAvailable = (Compare-RebarSemVer $cur $lat) -lt 0
        } elseif ($tag -ne "" -and $CurrentVersion -ne "") {
            $result.UpdateAvailable = -not [string]::Equals($tag.TrimStart("vV"), $CurrentVersion.TrimStart("vV"), [StringComparison]::OrdinalIgnoreCase)
        }
        $assets = @($rel.assets)
        $asset = Get-RebarReleaseAsset $assets '(?i)FULL.*\.zip$'
        if ($null -ne $asset) {
            $result.AssetUrl = [string]$asset.browser_download_url
            if ($null -ne $asset.PSObject.Properties["size"]) { $result.AssetSize = [long]$asset.size }
        }
        $sums = @($assets | Where-Object { [string]$_.name -match '(?i)SHA256SUMS|checksums' } | Select-Object -First 1)
        if ($sums.Count -gt 0) { $result.ChecksumsUrl = [string]$sums[0].browser_download_url }
    } catch {
        $result.Error = $_.Exception.Message
    }
    $result
}

function Open-RebarReleasePage($UpdateInfo) {
    $url = "https://github.com/$(Get-RebarUpdateRepo)/releases/latest"
    if ($null -ne $UpdateInfo -and [string]$UpdateInfo.ReleaseUrl -ne "") { $url = [string]$UpdateInfo.ReleaseUrl }
    Start-Process $url
}

function Open-RebarReleaseAsset($UpdateInfo) {
    if ($null -eq $UpdateInfo) { Open-RebarReleasePage $null; return }
    if ([string]$UpdateInfo.AssetUrl -ne "") { Start-Process ([string]$UpdateInfo.AssetUrl); return }
    Open-RebarReleasePage $UpdateInfo
}

function Get-RebarCommunityLinks {
    @(
        [pscustomobject]@{
            Id = "fluxer"; Title = "Join Fluxer"; Detail = "Rebar community chat"
            Url = "https://fluxer.gg/ujtj7ikc"
        },
        [pscustomobject]@{
            Id = "discussions"; Title = "GitHub Discussions"; Detail = "Questions and setup help"
            Url = "https://github.com/UncleTyrone/Rebar/discussions"
        },
        [pscustomobject]@{
            Id = "issues"; Title = "GitHub Issues"; Detail = "Bug reports with zip-logs"
            Url = "https://github.com/UncleTyrone/Rebar/issues"
        },
        [pscustomobject]@{
            Id = "releases"; Title = "Releases"; Detail = "Download rebar.exe builds"
            Url = "https://github.com/UncleTyrone/Rebar/releases/latest"
        }
    )
}
