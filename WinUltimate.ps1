# Bori3Design WinUltimate Utility - strips an existing Windows 10 or 11 install down to what Windows and games need.
#   Start.cmd                     opens the app (asks for admin)
# Setting names were checked against WinUtil (Chris Titus Tech, MIT) and tiny11builder (ntdevlabs), AtlasOS and ReviOS.
# Cleaning places were checked against BleachBit, mCleaner, Little Registry Cleaner, CrapFixer and FluentCleaner. The code is our own.
# Names of more preinstalled apps come from Win11Debloat (Raphire, MIT).
#   WinUltimate.ps1 -Preview     lists what it would change, changes nothing, no admin needed
#   WinUltimate.ps1 -Clean       everyday cleaning without the window, no admin needed
param([switch]$Preview, [switch]$Load, [switch]$Clean)

$ErrorActionPreference = 'Stop'
function Test-Admin { ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator) }
# Ask for admin first, so nothing is prepared twice. Too old Windows gets its message further down, without this question.
if (-not ($Preview -or $Load -or $Clean) -and [Environment]::OSVersion.Version.Build -ge 17763 -and -not (Test-Admin)) {
    try { Start-Process powershell.exe -Verb RunAs -WindowStyle Hidden -ArgumentList "-NoProfile -STA -ExecutionPolicy Bypass -File `"$PSCommandPath`"" } catch { 'Admin permission was declined. Nothing changed.' }
    return
}
$script:DataDir = Join-Path $env:ProgramData 'WinUltimate'
$script:SkipUserSettings = $false
$script:Version = '1.5.0'
$script:ScanNotes = @()
$script:Catalog = New-Object System.Collections.ArrayList

# Never touched, even if somebody adds them to the list below by mistake.
$script:ProtectedServices = '^(WinDefend|WdNisSvc|MDCoreSvc|Sense|SecurityHealthService|wscsvc|mpssvc|BFE|wuauserv|UsoSvc|WaaSMedicSvc|BITS|TrustedInstaller|CryptSvc|AppXSvc|ClipSVC|InstallService|StateRepository|LicenseManager|RpcSs|RpcEptMapper|DcomLaunch|PlugPlay|Power|ProfSvc|UserManager|Schedule|EventLog|Winmgmt|Audiosrv|AudioEndpointBuilder|Dhcp|Dnscache|nsi|NlaSvc|netprofm|WlanSvc|bthserv|hidserv|SysMain|GamingServices.*|GameInput.*|Xbl.*|Xbox.*|WpcMonSvc|EasyAntiCheat.*|BEService|vgc|vgk|NVDisplay.*|Rtk.*|Amd.*)$'
$script:ProtectedApps = '^(Microsoft\.WindowsStore|Microsoft\.StorePurchaseApp|Microsoft\.DesktopAppInstaller|Microsoft\.SecHealthUI|Microsoft\.VCLibs.*|Microsoft\.UI\.Xaml.*|Microsoft\.NET\..*|Microsoft\.WindowsAppRuntime.*|MicrosoftCorporationII\.WinAppRuntime.*|Microsoft\.GamingServices|Microsoft\.XboxIdentityProvider|Microsoft\.Xbox\.TCUI|Microsoft\.Windows\.(?!DevHome$|AIHub$|Teams$|Copilot$|CrossDevice$|Ai\.Copilot\.Provider$).*|MicrosoftWindows\.Client\.(CBS|Core|FileExp|OOBE|Photon)|MicrosoftCorporationII\.MicrosoftFamily|.*VideoExtension.*|.*ImageExtension.*)$'

# $Requires: only show the item if one of these paths exists.
function Add-Item2($Level, $Kind, $Name, $Targets, $Note, $Requires) {
    [void]$script:Catalog.Add([pscustomobject]@{
        Id = "$Kind/$Name"; Level = $Level; Kind = $Kind; Name = $Name; Targets = @($Targets); Note = $Note; Requires = @($Requires | Where-Object { $_ }) })
}

# What kind of PC this is. Options that make no sense on it are left out.
function Get-PcInfo {
    $c = $null; $kind = 1
    try { $c = Get-CimInstance Win32_ComputerSystem -Property PCSystemType, PartOfDomain, UserName; $kind = (Get-CimInstance Win32_OperatingSystem -Property ProductType).ProductType } catch { }
    $build = [Environment]::OSVersion.Version.Build
    @{ Build = $build; Win11 = $build -ge 22000; Laptop = $c.PCSystemType -eq 2; Work = [bool]$c.PartOfDomain; User = $c.UserName; Server = $kind -ne 1 }
}
$script:OnlyOn = @{
    win11   = 'Classic right-click menu', 'Smoother games in a window', 'Start lists all apps by name', 'File Explorer does not wait in the background', 'Compact File Explorer', 'Taskbar icons on the left', 'More pins in Start', 'End task from the taskbar', 'Hide Gallery and Home in File Explorer', 'Hide Recommended in Start',
              'Snap layouts on the maximize button', 'Layout bar when dragging a window up', 'Phone panel in Start', 'Resume from phone', 'Windows control of RGB lighting', 'Battery percentage on the taskbar', 'Copilot on the taskbar'
    win10   = 'Cortana, People, Meet Now and News on the taskbar', 'Smaller taskbar buttons'
    laptop  = 'Battery percentage on the taskbar'
    desktop = 'Ultimate Performance power plan', 'No power saving for background programs'
    home    = 'Offline network files', 'Sharing files from this PC'
}
function Test-Fits($Item) {
    $n = $Item.Name; $o = $script:OnlyOn
    -not (($n -in $o.win11 -and -not $script:PC.Win11) -or ($n -in $o.win10 -and $script:PC.Win11) -or ($n -in $o.laptop -and -not $script:PC.Laptop) -or
        ($n -in $o.desktop -and $script:PC.Laptop) -or ($n -in $o.home -and $script:PC.Work))
}

function Initialize-Catalog {
    if (-not $script:PC) { $script:PC = Get-PcInfo }
    $script:Catalog.Clear()
    $cdm = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'
    $pol = 'HKLM:\SOFTWARE\Policies\Microsoft'
    $pp  = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies'
    $ccs = 'HKLM:\SYSTEM\CurrentControlSet'
    $adv = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
    $cv  = 'HKCU:\Software\Microsoft\Windows\CurrentVersion'

    # ---- Recommended: no real downside for a gaming PC
    Add-Item2 Recommended app 'News, Weather and Bing apps' 'Microsoft.BingNews','Microsoft.BingWeather','Microsoft.BingSearch' 'Removes the apps'
    Add-Item2 Recommended app 'Office, Outlook and Teams promos' 'Microsoft.MicrosoftOfficeHub','Microsoft.OutlookForWindows','MicrosoftTeams','MSTeams','Microsoft.Windows.Teams','Microsoft.SkypeApp','microsoft.windowscommunicationsapps','Microsoft.OfficePushNotificationUtility' 'Skip this if you use the new Outlook or Teams'
    Add-Item2 Recommended app 'Copilot and built-in AI apps' 'Microsoft.Copilot','Microsoft.Windows.Copilot','Microsoft.Windows.Ai.Copilot.Provider','MicrosoftWindows.Client.CoreAI','Microsoft.549981C3F5F10' 'Includes Recall and Cortana'
    Add-Item2 Recommended app 'Help, Tips and Feedback' 'Microsoft.GetHelp','Microsoft.Getstarted','Microsoft.WindowsFeedbackHub' 'Removes the apps'
    Add-Item2 Recommended app 'Old and unused Microsoft apps' 'Microsoft.People','Microsoft.WindowsMaps','Microsoft.ZuneVideo','Microsoft.MixedReality.Portal','Microsoft.Microsoft3DViewer','Microsoft.PowerAutomateDesktop','Microsoft.MicrosoftSolitaireCollection','Microsoft.Windows.DevHome','Microsoft.Wallet','Microsoft.MSPaint','Microsoft.Print3D','Microsoft.Messaging','Microsoft.OneConnect','Microsoft.NetworkSpeedTest','Microsoft.Office.Sway','Microsoft.News' 'Includes Solitaire and Power Automate'
    Add-Item2 Recommended app 'Bundled third-party apps' 'king.com.CandyCrushSaga','king.com.CandyCrushSodaSaga','Facebook.Facebook','7EE7776C.LinkedInforWindows','Disney.37853FC22B2CE','king.com.BubbleWitch3Saga','TikTok.TikTok','Twitter.Twitter' 'Removes the apps'
    Add-Item2 Recommended app 'Extra Microsoft apps' 'Microsoft.3DBuilder','Microsoft.BingFinance','Microsoft.BingFoodAndDrink','Microsoft.BingHealthAndFitness','Microsoft.BingSports','Microsoft.BingTranslator','Microsoft.BingTravel','Microsoft.Windows.AIHub' 'Finance, Sports, Travel, 3D Builder and AI Hub'
    Add-Item2 Recommended app 'Extra bundled games and wallpapers' 'flaregamesGmbH.RoyalRevolt','flaregamesGmbH.RoyalRevolt2','Sidia.LiveWallpaper' 'Removes the apps'
    Add-Item2 Recommended app 'Widgets' 'MicrosoftWindows.Client.WebExperience','Microsoft.WidgetsPlatformRuntime','Microsoft.StartExperiencesApp' 'Removes the Widgets board'
    Add-Item2 Recommended reg 'Ads and automatic app installs' @(
        "$cdm|RotatingLockScreenOverlayEnabled|0","$cdm|ContentDeliveryAllowed|0","$cdm|SubscribedContentEnabled|0","$cdm|PreInstalledAppsEverEnabled|0",
        "$pol\Windows\CloudContent|DisableConsumerAccountStateContent|1","$pol\Windows\CloudContent|DisableCloudOptimizedContent|1",
        "$cdm|SilentInstalledAppsEnabled|0","$cdm|PreInstalledAppsEnabled|0","$cdm|OemPreInstalledAppsEnabled|0",
        "$cdm|SystemPaneSuggestionsEnabled|0","$cdm|SoftLandingEnabled|0","$cdm|SubscribedContent-310093Enabled|0",
        "$cdm|SubscribedContent-338388Enabled|0","$cdm|SubscribedContent-338389Enabled|0","$cdm|SubscribedContent-338393Enabled|0",
        "$cdm|SubscribedContent-338387Enabled|0","$cdm|SubscribedContent-353698Enabled|0","$pol\Windows\AdvertisingInfo|DisabledByGroupPolicy|1",
        "$cdm|SubscribedContent-353694Enabled|0","$cdm|SubscribedContent-353696Enabled|0",
        "$cv\AdvertisingInfo|Enabled|0","$cv\UserProfileEngagement|ScoobeSystemSettingEnabled|0","$cv\Explorer\Advanced|ShowSyncProviderNotifications|0","$pol\Windows\Windows Search|EnableDynamicContentInWSB|0","$cv\Explorer\Advanced|Start_IrisRecommendations|0",
        "$pol\Windows\CloudContent|DisableWindowsConsumerFeatures|1") 'Also stops changing lock screen pictures'
    Add-Item2 Recommended reg 'Diagnostic data and activity history' @(
        "$pol\Windows\DataCollection|AllowTelemetry|0","$pol\Windows\System|PublishUserActivities|0",
        "$pol\Windows\System|UploadUserActivities|0","$pol\Windows\System|EnableActivityFeed|0",
        "$pol\Windows\DataCollection|LimitDiagnosticLogCollection|1","$pol\Windows\DataCollection|LimitDumpCollection|1","$pol\Windows\DataCollection|AllowDeviceNameInTelemetry|0",
        "$pol\Windows\DataCollection|DoNotShowFeedbackNotifications|1","$pol\SQMClient\Windows|CEIPEnable|0","$pol\MRT|DontReportInfectionInformation|1",
        'HKLM:\SYSTEM\CurrentControlSet\Control\WMI\Autologger\Diagtrack-Listener|Start|0',"HKCU:\Software\Microsoft\Siuf\Rules|NumberOfSIUFInPeriod|0") 'Sends only the minimum Windows Pro and Home allow'
    Add-Item2 Recommended reg 'Typing, speech and ad personalisation' @(
        "$cv\Privacy|TailoredExperiencesWithDiagnosticDataEnabled|0","HKCU:\Software\Microsoft\Speech_OneCore\Settings\OnlineSpeechPrivacy|HasAccepted|0",
        "HKCU:\Software\Microsoft\Input\TIPC|Enabled|0","HKCU:\Software\Microsoft\Input\Settings|InsightsEnabled|0","$pol\InputPersonalization|AllowInputPersonalization|0",
        "$pol\Windows\TabletPC|PreventHandwritingDataSharing|1","$pol\Windows\HandwritingErrorReports|PreventHandwritingErrorReports|1","HKCU:\Software\Microsoft\InputPersonalization|RestrictImplicitInkCollection|1",
        "HKCU:\Software\Microsoft\InputPersonalization|RestrictImplicitTextCollection|1","HKCU:\Software\Microsoft\InputPersonalization\TrainedDataStore|HarvestContacts|0",
        "HKCU:\Software\Microsoft\Personalization\Settings|AcceptedPrivacyPolicy|0") 'Online voice typing stops working'
    $orch = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Orchestrator'
    Add-Item2 Recommended reg 'Removed apps coming back' @(
        "$pol\PushToInstall|DisablePushToInstall|1","$pol\Teams|DisableInstallation|1","$pol\Windows\Windows Chat|ChatIcon|3",
        "$orch\UScheduler_Oobe\OutlookUpdate|workCompleted|1","$orch\UScheduler\OutlookUpdate|workCompleted|1","$orch\UScheduler\DevHomeUpdate|workCompleted|1") 'Blocks silent Teams, Outlook and Dev Home installs'
    Add-Item2 Recommended reg 'Edge promos, shopping and sidebar' @(
        "$pol\Edge|HubsSidebarEnabled|0","$pol\Edge|EdgeShoppingAssistantEnabled|0","$pol\Edge|ShowMicrosoftRewards|0","$pol\Edge|ShowRecommendationsEnabled|0",
        "$pol\Edge|PersonalizationReportingEnabled|0","$pol\Edge|DefaultBrowserSettingsCampaignEnabled|0","$pol\Edge|DiagnosticData|0","$pol\Edge|UserFeedbackAllowed|0",
        "$pol\Edge|HideFirstRunExperience|1","$pol\Edge|MicrosoftEdgeInsiderPromotionEnabled|0","$pol\Edge|WalletDonationEnabled|0",
        "$pol\Edge|DefaultBrowserSettingEnabled|0","$pol\Edge|NewTabPageHideDefaultTopSites|1") 'Browsing works as before' "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe"
    Add-Item2 Recommended reg 'Windows AI, Copilot, Recall and Widgets' @(
        "HKCU:\Software\Policies\Microsoft\Windows\WindowsCopilot|TurnOffWindowsCopilot|1",
        "$pol\Windows\WindowsAI|DisableAIDataAnalysis|1","$pol\Windows\WindowsAI|AllowRecallEnablement|0",
        "$pol\Windows\WindowsCopilot|TurnOffWindowsCopilot|1","HKLM:\SOFTWARE\Policies\WindowsNotepad|DisableAIFeatures|1",
        "$pol\Windows\WindowsAI|DisableClickToDo|1","$pol\Windows\WindowsAI|DisableSettingsAgent|1",
        "$pp\Paint|DisableCocreator|1","$pp\Paint|DisableImageCreator|1","$pp\Paint|DisableGenerativeFill|1","$pp\Paint|DisableGenerativeErase|1","$pp\Paint|DisableRemoveBackground|1",
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\generativeAI|Value|s:Deny',
        "$pol\Dsh|AllowNewsAndInterests|0") 'Also turns off AI in Paint and Notepad'
    Add-Item2 Recommended reg 'Web results in Start search' @(
        'HKCU:\Software\Policies\Microsoft\Windows\Explorer|DisableSearchBoxSuggestions|1',"$pol\Windows\Explorer|DisableSearchBoxSuggestions|1","$cv\Search|BingSearchEnabled|0",
        "$cv\SearchSettings|IsStoreSuggestionsEnabled|0","$cv\SearchSettings|IsAADCloudSearchEnabled|0","$cv\SearchSettings|IsMSACloudSearchEnabled|0","$cv\SearchSettings|IsDeviceSearchHistoryEnabled|0",
        "$pol\Windows\Windows Search|AllowCloudSearch|0","$pol\Windows\Windows Search|ConnectedSearchUseWeb|0","$pol\Windows\Windows Search|AllowSearchToUseLocation|0") 'Start searches only your PC and keeps no history'
    Add-Item2 Recommended reg 'Edge running in the background' "$pol\Edge|StartupBoostEnabled|0","$pol\Edge|BackgroundModeEnabled|0" 'Edge still works when opened' "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe"
    Add-Item2 Recommended reg 'Background game recording' 'HKCU:\System\GameConfigStore|GameDVR_Enabled|0',"$cv\GameDVR|AppCaptureEnabled|0" 'Game Bar clips stop; NVIDIA recording is not affected'
    Add-Item2 Recommended reg 'Sharing updates with other PCs' "$pol\Windows\DeliveryOptimization|DODownloadMode|0" 'Updates still download from Microsoft'
    Add-Item2 Recommended svc 'Telemetry services' 'DiagTrack','dmwappushservice' 'Stops the main data collection service'
    Add-Item2 Recommended svc 'Demo, fax, maps and remote registry services' 'RetailDemo','Fax','MapsBroker','RemoteRegistry','WMPNetworkSvc' 'Not used by games'
    Add-Item2 Recommended svc 'PC maker usage reporting' 'HpTouchpointAnalyticsService','DDVDataCollector','DDVRulesProcessor','DDVCollectorSvcApi','ASUSSystemAnalysis','ASUSSystemDiagnosis' 'HP, Dell and ASUS; their support apps may stop checking this PC'
    Add-Item2 Recommended task 'Telemetry scheduled tasks' @(
        '\Microsoft\Windows\Application Experience\Microsoft Compatibility Appraiser','\Microsoft\Windows\Application Experience\ProgramDataUpdater',
        '\Microsoft\Windows\Customer Experience Improvement Program\Consolidator','\Microsoft\Windows\Customer Experience Improvement Program\UsbCeip',
        '\Microsoft\Windows\Autochk\Proxy','\Microsoft\Windows\DiskDiagnostic\Microsoft-Windows-DiskDiagnosticDataCollector',
        '\Microsoft\Windows\Feedback\Siuf\DmClient','\Microsoft\Windows\Feedback\Siuf\DmClientOnScenarioDownload',
        '\Microsoft\Windows\Windows Error Reporting\QueueReporting',
        '\Microsoft\Windows\Application Experience\MareBackup','\Microsoft\Windows\PI\Sqm-Tasks','\Microsoft\Windows\Power Efficiency Diagnostics\AnalyzeSystem',
        '\Microsoft\Windows\Device Information\Device','\Microsoft\Windows\Device Information\Device User') 'Stops scheduled data collection'

    Add-Item2 Recommended reg 'Crash reports to Microsoft' "$pol\Windows\Windows Error Reporting|Disabled|1","$pol\Windows\Windows Error Reporting|DontSendAdditionalData|1" 'Uses the supported setting; the service stays'
    Add-Item2 Recommended reg 'NVIDIA, Office and developer tool telemetry' @(
        'HKCU:\Software\NVIDIA Corporation\NVControlPanel2\Client|OptInOrOutPreference|0','HKCU:\Software\Policies\Microsoft\office\16.0\common|sendcustomerdata|0',
        'HKCU:\Software\Policies\Microsoft\office\16.0\common|qmenable|0','HKCU:\Software\Policies\Microsoft\office\common\clienttelemetry|sendtelemetry|3',
        "$ccs\Control\Session Manager\Environment|DOTNET_CLI_TELEMETRY_OPTOUT|s:1","$ccs\Control\Session Manager\Environment|POWERSHELL_TELEMETRY_OPTOUT|s:1") 'The programs work as before'
    Add-Item2 Recommended reg 'Tips, banners and account nags' @(
        "$pp\Explorer|AllowOnlineTips|0","$pol\Windows\CloudContent|DisableSoftLanding|1","$adv|Start_AccountNotifications|0","$pol\Windows\OOBE|DisablePrivacyExperience|1",
        'HKLM:\SOFTWARE\Microsoft\WindowsUpdate\UX\Settings|HideMCTLink|1','HKCU:\Control Panel\International\User Profile|HttpAcceptLanguageOptOut|1') 'Fewer interruptions in Start and Settings'
    Add-Item2 Recommended reg 'Updates restarting or waking your PC' "$pol\Windows\WindowsUpdate\AU|NoAutoRebootWithLoggedOnUsers|1","$pol\Windows\WindowsUpdate\AU|AUPowerManagement|0","$pol\Windows\Task Scheduler\Maintenance|WakeUp|0" 'Updates still install; you choose when to restart'
    Add-Item2 Recommended reg 'Store hiding apps you rarely use' "$pol\Windows\Appx|AllowAutomaticAppArchiving|0" 'Apps stay installed instead of being archived'

    Add-Item2 Recommended reg 'AI features in Edge' @('CopilotPageContext', 'CopilotCDPPageContext', 'EdgeEntraCopilotPageContext', 'Microsoft365CopilotChatIconEnabled', 'EdgeHistoryAISearchEnabled', 'ComposeInlineEnabled', 'NewTabPageBingChatEnabled' | ForEach-Object { "$pol\Edge|$_|0" }) 'Copilot can no longer read your pages' "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe"
    Add-Item2 Recommended reg 'Cortana, People, Meet Now and News on the taskbar' "$pol\Windows\Windows Search|AllowCortana|0","$pol\Windows\Windows Search|DisableWebSearch|1","$cv\Search|CortanaConsent|0","$pol\Windows\Windows Feeds|EnableFeeds|0","$pp\Explorer|HideSCAMeetNow|1",'HKCU:\Software\Policies\Microsoft\Windows\Explorer|HidePeopleBar|1' 'The search box itself stays'
    Add-Item2 Recommended svc 'Windows AI service' 'WSAIFabricSvc' 'Used by Recall and other built-in AI'

    # ---- Deep: a feature goes away
    Add-Item2 Deep reg 'Remote Assistance' "$ccs\Control\Remote Assistance|fAllowToGetHelp|0","$ccs\Control\Remote Assistance|fAllowFullControl|0" 'Others cannot take over this PC with it'
    Add-Item2 Deep reg 'Anonymous network access' "$ccs\Control\Lsa|RestrictAnonymous|1","$ccs\Control\Lsa|RestrictAnonymousSAM|1","$ccs\Services\LanManServer\Parameters|RestrictNullSessAccess|1","$pol\Windows NT\DNSClient|EnableMulticast|0" 'Safer; very old network drives may not be found by name'
    Add-Item2 Deep reg 'Nearby sharing' "$cv\CDP|NearShareChannelUserAuthzPolicy|0","$cv\CDP|CdpSessionUserAuthzPolicy|1" 'No sending files to nearby PCs'
    Add-Item2 Deep reg 'Find my device and lock screen camera' "$pol\FindMyDevice|AllowFindMyDevice|0","$pol\Windows\Personalization|NoLockScreenCamera|1" 'A lost PC cannot be located'
    Add-Item2 Deep reg 'Clipboard syncing between devices' "$pol\Windows\System|AllowCrossDeviceClipboard|0" 'Windows+V still works on this PC'
    Add-Item2 Deep reg 'Classic Outlook switching to the new one' 'HKCU:\Software\Policies\Microsoft\Office\16.0\Outlook\Options\General|DoNewOutlookAutoMigration|0','HKCU:\Software\Policies\Microsoft\Office\16.0\Outlook\Preferences|NewOutlookMigrationUserSetting|0' 'You keep the Outlook you have' "$env:ProgramFiles\Microsoft Office\root\Office16\OUTLOOK.EXE","${env:ProgramFiles(x86)}\Microsoft Office\root\Office16\OUTLOOK.EXE"
    Add-Item2 Deep reg 'Speech model downloads' "$pol\Speech|AllowSpeechModelUpdate|0" 'Voice recognition stops improving'
    Add-Item2 Deep reg 'Windows Insider previews' "$pol\Windows\WindowsUpdate|ManagePreviewBuilds|1","$pol\Windows\WindowsUpdate|ManagePreviewBuildsPolicyValue|0","$pol\Windows\PreviewBuilds|AllowBuildPreview|0" 'Skip this if you use Insider builds'
    Add-Item2 Deep app 'Phone Link and cross-device' 'Microsoft.YourPhone','MicrosoftWindows.CrossDevice','Microsoft.Windows.CrossDevice' 'No phone messages or calls on the PC'
    Add-Item2 Deep app 'Clipchamp, To Do and Quick Assist' 'Clipchamp.Clipchamp','Microsoft.Todos','MicrosoftCorporationII.QuickAssist' 'Unsaved local Clipchamp projects are lost'
    Add-Item2 Deep reg 'Resume from phone' "$cv\CrossDeviceResume\Configuration|IsResumeAllowed|0" 'Stops the CrossDeviceResume process'
    Add-Item2 Deep reg 'PC maker auto-installed software' "$pol\Windows\Device Metadata|PreventDeviceMetadataFromNetwork|1",'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager|DisableWpbtExecution|1','HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Device Installer|DisableCoInstallers|1' 'Stops firmware, mice and keyboards adding their apps'
    Add-Item2 Deep svc 'Offline network files' 'CscService' 'Only used on company networks'
    Add-Item2 Deep svc 'Location' 'lfsvc' 'No location for weather, maps or Find my device'
    Add-Item2 Deep svc 'Smart card, NFC and wallet' 'SCardSvr','ScDeviceEnum','SCPolicySvc','SEMgrSvc','WalletService' 'Skip this if you sign in with a card'
    Add-Item2 Deep svc 'Phone calls' 'PhoneSvc' 'Only used by phone and calling apps'
    Add-Item2 Deep feature 'Old Windows features' 'SMB1Protocol','MicrosoftWindowsPowerShellV2Root','WorkFolders-Client','Printing-XPSServices-Features' 'DirectPlay and .NET 3.5 stay for old games'
    Add-Item2 Deep capability 'Old Windows add-ons' 'App.StepsRecorder','Browser.InternetExplorer','MathRecognizer','Microsoft.Windows.WordPad','Print.Fax.Scan','XPS.Viewer' 'Removes Steps Recorder, WordPad and fax tools'
    Add-Item2 $(if ($script:PC.Laptop) { 'You decide' } else { 'Deep' }) hibernate 'Hibernation and Fast Startup' 'hibernation' $(if ($script:PC.Laptop) { 'Frees several GB; open work is lost if the battery runs out in sleep' } else { 'Frees several GB; sleep still works' })

    # ---- You decide: never ticked by a preset
    # A threshold above any normal amount of RAM makes Windows group services into fewer processes.
    Add-Item2 'You decide' reg 'Separate process for every service' 'HKLM:\SYSTEM\CurrentControlSet\Control|SvcHostSplitThresholdInKB|268435456' 'Saves RAM; if one service crashes, others go with it'
    Add-Item2 'You decide' reg 'Brave wallet, rewards, VPN, news and AI' @(
        'BraveRewardsDisabled|1','BraveWalletDisabled|1','BraveVPNDisabled|1','BraveNewsDisabled|1','BraveTalkDisabled|1','BraveAIChatEnabled|0','BraveStatsPingEnabled|0','BraveP3AEnabled|0','MetricsReportingEnabled|0','UrlKeyedAnonymizedDataCollectionEnabled|0' |
        ForEach-Object { "HKLM:\SOFTWARE\Policies\BraveSoftware\Brave|$_" }) 'Skip this if you use Brave Wallet or Rewards' @("$env:ProgramFiles\BraveSoftware","$env:LOCALAPPDATA\BraveSoftware")
    Add-Item2 'You decide' reg 'OneDrive syncing' "$pol\Windows\OneDrive|DisableFileSyncNGSC|1" 'Files that are only online cannot be opened from this PC' @("$env:LOCALAPPDATA\Microsoft\OneDrive\OneDrive.exe","$env:ProgramFiles\Microsoft OneDrive\OneDrive.exe")
    Add-Item2 'You decide' reserved 'Disk space reserved for updates' 'reserved storage' 'Frees about 7 GB; updates can fail if the disk fills up'
    Add-Item2 'You decide' reg 'Settings sync' "$pol\Windows\SettingSync|DisableSettingSync|2","$pol\Windows\SettingSync|DisableSettingSyncUserOverride|1" 'Theme, Wi-Fi and other settings stay on this PC only'
    Add-Item2 'You decide' reg 'Recent files and most used apps' "$cv\Explorer|ShowRecent|0","$cv\Explorer|ShowFrequent|0","$adv|Start_TrackDocs|0","$adv|Start_TrackProgs|0" 'Start, File Explorer and Run remember less'
    Add-Item2 'You decide' reg 'Store apps updating themselves' 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsStore\WindowsUpdate|AutoDownload|2' 'You have to update Store apps by hand'
    Add-Item2 'You decide' reg 'Old program help and inventory' "$pol\Windows\AppCompat|DisablePCA|1","$pol\Windows\AppCompat|DisableUAR|1","$pol\Windows\AppCompat|DisableInventory|1","$pol\Windows\AppCompat|AITEnable|0" 'Windows stops suggesting fixes for old games'
    Add-Item2 'You decide' reg 'Automatic fixes for crashing programs' 'HKLM:\SOFTWARE\Microsoft\FTH|Enabled|0' 'Games slowed by these fixes speed up; crashing ones may crash more'
    Add-Item2 'You decide' reg 'Waiting for apps at shutdown' 'HKCU:\Control Panel\Desktop|HungAppTimeout|s:2000','HKCU:\Control Panel\Desktop|WaitToKillAppTimeout|s:2000' 'Apps get 2 seconds to save before closing'
    Add-Item2 'You decide' reg 'Windows control of RGB lighting' 'HKCU:\Software\Microsoft\Lighting|AmbientLightingEnabled|0' 'Your RGB app takes over'
    Add-Item2 'You decide' reg 'Game Bar opening from a controller' 'HKCU:\Software\Microsoft\GameBar|UseNexusForGameBarEnabled|0','HKCU:\Software\Microsoft\GameBar|ShowStartupPanel|0' 'The Xbox button no longer opens Game Bar'
    Add-Item2 'You decide' svc 'Finding other PCs on your network' 'FDResPub','fdPHost' 'Network in File Explorer stays empty'
    Add-Item2 'You decide' svc 'Repairing moved shortcuts' 'TrkWks' 'Shortcuts to moved files may break'
    Add-Item2 'You decide' svc 'Search indexing' 'WSearch' 'File search gets much slower'
    Add-Item2 'You decide' svc 'Printing and scanning' 'Spooler','stisvc' 'Printers, Print to PDF and scanners stop working'
    Add-Item2 'You decide' svc 'Sharing files from this PC' 'LanmanServer' 'Other PCs can no longer open your shared folders'
    Add-Item2 'You decide' svc 'Mobile hotspot' 'icssvc' 'This PC can no longer share its internet'
    Add-Item2 'You decide' svc 'Fingerprint and face sign-in' 'WbioSrvc' 'Make sure you know your PIN or password'
    Add-Item2 'You decide' svc 'HP and OMEN helper services' 'HPAppHelperCap','HPDiagsCap','HPNetworkCap','HPOmenCap','HPSysInfoCap' 'OMEN fan, lighting and performance controls may stop working'
    Add-Item2 'You decide' app 'Xbox app and Game Bar' 'Microsoft.GamingApp','Microsoft.XboxApp','Microsoft.XboxGameOverlay','Microsoft.XboxGamingOverlay','Microsoft.XboxSpeechToTextOverlay' 'Breaks Game Pass; some games may show a Game Bar popup'
    Add-Item2 'You decide' app 'Camera, Recorder, Clock and Media Player' 'Microsoft.WindowsCamera','Microsoft.WindowsSoundRecorder','Microsoft.WindowsAlarms','Microsoft.ZuneMusic' 'Removes the apps and their settings'
    Add-Item2 'You decide' app 'Sticky Notes and OneNote' 'Microsoft.MicrosoftStickyNotes','Microsoft.Office.OneNote' 'Notes that are not synced are deleted for good'
    Add-Item2 'You decide' reg 'Store apps running in the background' "$pol\Windows\AppPrivacy|LetAppsRunInBackground|2","$cv\BackgroundAccessApplications|GlobalUserDisabled|1" 'WhatsApp and other Store apps may stop notifying you'
    Add-Item2 'You decide' reg 'Transparency and animations' 'HKCU:\Control Panel\Desktop\WindowMetrics|MinAnimate|s:0',"$cv\Themes\Personalize|EnableTransparency|0","$cv\Explorer\Advanced|TaskbarAnimations|0" 'Flatter look, slightly less GPU work'
    Add-Item2 'You decide' cleanup 'Old Windows Update files' 'component store' 'Can take 10+ minutes; installed updates may no longer uninstall'

    Add-Item2 'You decide' reg 'Drivers from Windows Update' "$pol\Windows\WindowsUpdate|ExcludeWUDriversInQualityUpdate|1","$pol\Windows\DriverSearching|DontSearchWindowsUpdate|1" 'New devices may need drivers installed by hand'
    Add-Item2 'You decide' reg 'Updates on the day they come out' "$pol\Windows\WindowsUpdate|DeferFeatureUpdates|1","$pol\Windows\WindowsUpdate|DeferFeatureUpdatesPeriodInDays|365","$pol\Windows\WindowsUpdate|DeferQualityUpdates|1","$pol\Windows\WindowsUpdate|DeferQualityUpdatesPeriodInDays|4" 'Security updates wait 4 days, new Windows versions a year'
    Add-Item2 'You decide' reg 'All pop-up notifications' "$cv\PushNotifications|ToastEnabled|0" 'You also miss messages, calls and security alerts'
    Add-Item2 'You decide' reg 'Lock screen' "$pol\Windows\Personalization|NoLockScreen|1" 'Goes straight to sign-in; you still need your PIN'

    Add-Item2 'You decide' app 'Store versions of Spotify, Netflix and social apps' 'SpotifyAB.SpotifyMusic','4DF9E0F8.Netflix','BytedancePte.Ltd.TikTok','Facebook.InstagramBeta','Microsoft.Whiteboard' 'Skip this if you use one of them'
    Add-Item2 'You decide' reg 'Chrome running in the background' 'HKLM:\SOFTWARE\Policies\Google\Chrome|BackgroundModeEnabled|0' 'Closes fully when you close it; Chrome will say it is managed' @("$env:ProgramFiles\Google\Chrome\Application\chrome.exe", "${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe", "$env:LOCALAPPDATA\Google\Chrome\Application\chrome.exe")
    Add-Item2 'You decide' reg 'Brave running in the background' 'HKLM:\SOFTWARE\Policies\BraveSoftware\Brave|BackgroundModeEnabled|0' 'Closes fully when you close it; Brave will say it is managed' @("$env:ProgramFiles\BraveSoftware\Brave-Browser\Application\brave.exe", "$env:LOCALAPPDATA\BraveSoftware\Brave-Browser\Application\brave.exe")
    Add-Item2 'You decide' reg 'Chrome AI model download' 'HKLM:\SOFTWARE\Policies\Google\Chrome|GenAILocalFoundationalModelSettings|1' 'Saves about 4 GB; Chrome will say it is managed' "$env:LOCALAPPDATA\Google\Chrome\User Data"
    Add-Item2 'You decide' reg 'Chrome AI features' @('GeminiSettings|1', 'AIModeSetting|1', 'SearchContentSharingSettings|1', 'HelpMeWriteSettings|2', 'HistorySearchSettings|2', 'CreateThemesSettings|2', 'DevToolsGenAiSettings|2', 'FindAndFillWithGeminiSettings|2', 'TabCompareSettings|2' | ForEach-Object { "HKLM:\SOFTWARE\Policies\Google\Chrome|$_" }) 'Gemini, AI Mode and writing help; Chrome will say it is managed' "$env:LOCALAPPDATA\Google\Chrome\User Data"
    Add-Item2 'You decide' reg 'Edge collections and game panel' "$pol\Edge|EdgeCollectionsEnabled|0","$pol\Edge|GamerModeEnabled|0" 'Saved collections are hidden, not deleted' "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe"
    Add-Item2 'You decide' reg 'Updates installing without asking' "$pol\Windows\WindowsUpdate\AU|AUOptions|3" 'Windows downloads them, then waits for you; do not wait long'
    $y = 'You decide'
    Add-Item2 $y app 'Journal, Power BI and PC Manager' 'Microsoft.MicrosoftJournal','Microsoft.MicrosoftPowerBIForWindows','Microsoft.PCManager','Microsoft.MicrosoftPCManager' 'Journal pages that are not backed up are lost'
    Add-Item2 $y app 'Remote Desktop, Windows 365 and Office helpers' 'Microsoft.RemoteDesktop','MicrosoftCorporationII.Windows365','Microsoft.M365Companions' 'Skip this if you use them for work'
    Add-Item2 $y app 'WhatsApp' '5319275A.WhatsAppDesktop' 'Chats stay on your phone; you link this PC again later'
    Add-Item2 $y app 'Amazon, Prime Video, Hulu and Adobe Express' 'Amazon.com.Amazon','AmazonVideo.PrimeVideo','HULULLC.HULUPLUS','AdobeSystemsIncorporated.AdobePhotoshopExpress','AdobeSystemsIncorporated.AdobeCreativeCloudExpress' 'Skip this if you use one of them'
    Add-Item2 $y app 'OMEN Gaming Hub' 'AD2F1837.OMENCommandCenter' 'Controls fans, lights and performance modes on OMEN PCs'
    Add-Item2 $y app 'HP printer app' 'AD2F1837.HPPrinterControl' 'HP printers still print; scanning from the app stops'
    Add-Item2 $y app 'HP extra apps' @('HPAIExperienceCenter','HPConnectedMusic','HPConnectedPhotopoweredbySnapfish','HPDesktopSupportUtilities','HPEasyClean','HPFileViewer','HPJumpStarts','HPPCHardwareDiagnosticsWindows','HPPowerManager','HPQuickDrop','HPQuickTouch','HPRegistration','HPSureShieldAI','HPSystemInformation','HPWelcome','HPWorkWell' | ForEach-Object { "AD2F1837.$_" }) 'Promos and small helpers from HP'
    Add-Item2 $y app 'Samsung apps' @('SAMSUNGELECTRONICSCO.LTD.Bixby','SAMSUNGELECTRONICSCO.LTD.PCGallery','SAMSUNGELECTRONICSCO.LTD.PENUP','SAMSUNGELECTRONICSCO.LTD.SamsungScreenRecording','SAMSUNGELECTRONICSCO.LTD.SamsungStudio','SAMSUNGELECTRONICSCO.LTD.SamsungWelcome','SAMSUNGELECTRONICSCO.LTD.SmartThingsWindows',
        'SAMSUNGELECTRONICSCoLtd.MultiControl','SAMSUNGELECTRONICSCoLtd.SamsungFlux','SAMSUNGELECTRONICSCoLtd.SamsungNotes','SAMSUNGELECTRONICSCoLtd.SamsungQuickShare','SAMSUNGELECTRONICSCoLtd.SecondScreen') 'Notes and pictures that are not synced are lost'
    Add-Item2 $y app 'Acer, ASUS, Dell, Lenovo and LG extra apps' 'AcerIncorporated.AcerCareCenterS','AcerIncorporated.AcerRegistration','B9ECED6F.ASUSPCAssistant','B9ECED6F.ScreenPadMaster','DellInc.DellMobileConnect','E0469640.SmartAppearance','LenovoCompanyLimited.LenovoVantageService','LGElectronics.LGMonitorApp' 'Some also bring driver updates or screen settings'
    Add-Item2 'You decide' app 'PC maker support and promo apps' 'AD2F1837.HPSupportAssistant','AD2F1837.HPPrivacySettings','AD2F1837.myHP','DellInc.DellSupportAssistforPCs','DellInc.DellProductRegistration','DellInc.DellHelpSupport','DellInc.DellDigitalDelivery','DellInc.DellCustomerConnect','DellInc.MyDell','DellInc.DellUpdate','E046963F.LenovoCompanion','B9ECED6F.ASUSExpertWidget','B9ECED6F.Glidex' 'HP, Dell, Lenovo and ASUS; some also bring driver updates'
    Add-Item2 'You decide' reg 'Snap layouts on the maximize button' "$adv|EnableSnapAssistFlyout|0" 'Snapping with the keyboard still works'

    Add-Item2 'You decide' reg 'Phone panel in Start' "$cv\Start|RightCompanionToggledOpen|0" 'Hides the panel for a linked phone'
    Add-Item2 'You decide' reg 'Layout bar when dragging a window up' "$adv|EnableSnapBar|0" 'Dragging to a side or corner still snaps'
    Add-Item2 'You decide' reg 'Getting updates before everyone else' 'HKLM:\SOFTWARE\Microsoft\WindowsUpdate\UX\Settings|IsContinuousInnovationOptedIn|0' 'Security updates still arrive on time'

    # ---- Speed and feel: nothing is removed, ticked one by one
    $f = 'Speed and feel'
    Add-Item2 $f reg 'Give games more CPU time' 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile|SystemResponsiveness|10' 'Background tasks get 10% instead of 20%'
    Add-Item2 $f reg 'Start startup apps without a delay' "$cv\Explorer\Serialize|StartupDelayInMSec|0" 'Desktop may feel busier right after sign-in'
    Add-Item2 $f reg 'Turn off mouse acceleration' 'HKCU:\Control Panel\Mouse|MouseSpeed|s:0','HKCU:\Control Panel\Mouse|MouseThreshold1|s:0','HKCU:\Control Panel\Mouse|MouseThreshold2|s:0' 'Aim will feel different at first'
    Add-Item2 $f reg 'No Sticky Keys popups in games' 'HKCU:\Control Panel\Accessibility\StickyKeys|Flags|s:506','HKCU:\Control Panel\Accessibility\Keyboard Response|Flags|s:122','HKCU:\Control Panel\Accessibility\ToggleKeys|Flags|s:58' 'Shift five times does nothing'
    Add-Item2 $f reg 'Keep game volume during calls' 'HKCU:\Software\Microsoft\Multimedia\Audio|UserDuckingPreference|3' 'Windows stops lowering other sounds'
    Add-Item2 $f reg 'End task from the taskbar' "$adv\TaskbarDeveloperSettings|TaskbarEndTask|1" 'Right-click a frozen game to close it'
    Add-Item2 $f reg 'Instant menus' 'HKCU:\Control Panel\Desktop|MenuShowDelay|s:0' 'No hover delay'
    Add-Item2 $f reg 'Classic right-click menu' 'HKCU:\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32||s:' 'The full menu opens straight away'
    Add-Item2 $f reg 'Show file extensions' "$adv|HideFileExt|0" 'Makes fake files such as photo.jpg.exe easier to spot'
    Add-Item2 $f reg 'Open File Explorer to This PC' "$adv|LaunchTo|1" 'Instead of Home'
    Add-Item2 $f reg 'Hide Gallery and Home in File Explorer' 'HKCU:\Software\Classes\CLSID\{e88865ea-0e1c-4e20-9aa6-edcd0212c87c}|System.IsPinnedToNameSpaceTree|0','HKCU:\Software\Classes\CLSID\{f874310e-b6b7-47dc-bc84-b9e6b38f5903}|System.IsPinnedToNameSpaceTree|0' 'Cleaner sidebar'
    Add-Item2 $f reg 'Compact File Explorer' "$adv|UseCompactMode|1" 'Less space between files'
    Add-Item2 $f reg 'Taskbar icons on the left' "$adv|TaskbarAl|0" 'Like Windows 10'
    Add-Item2 $f reg 'Hide the Task View button' "$adv|ShowTaskViewButton|0" 'Windows+Tab still works'
    Add-Item2 $f reg 'More pins in Start' "$adv|Start_Layout|1" 'Fewer recommendations'
    Add-Item2 $f reg 'Dark mode' "$cv\Themes\Personalize|AppsUseLightTheme|0","$cv\Themes\Personalize|SystemUsesLightTheme|0" 'Windows and apps'
    Add-Item2 $f reg 'No browser tabs in Alt+Tab' "$adv|MultiTaskingAltTabFilter|3" 'Shows windows only'
    Add-Item2 $f reg 'No shake to minimise' "$adv|DisallowShaking|1" 'Shaking a window does nothing'
    Add-Item2 $f reg 'No AutoPlay for drives' "$cv\Explorer\AutoplayHandlers|DisableAutoplay|1" 'Nothing opens when you plug in a USB stick'

    Add-Item2 $f reg 'Game Mode on' 'HKCU:\Software\Microsoft\GameBar|AllowAutoGameMode|1','HKCU:\Software\Microsoft\GameBar|AutoGameModeEnabled|1' 'Windows puts the game first'
    Add-Item2 $f power 'Ultimate Performance power plan' 'ultimate performance' 'Replaces your current plan; uses more power, not for laptops'
    Add-Item2 $f reg 'Turn off multiplane overlay' 'HKLM:\SOFTWARE\Microsoft\Windows\Dwm|OverlayTestMode|5' 'Only if you see flicker or stutter; can add delay in windowed games'
    Add-Item2 $f reg 'Prefer IPv4 over IPv6' "$ccs\Services\Tcpip6\Parameters|DisabledComponents|32" 'Only helps if your IPv6 connection is slow; IPv6 still works'
    Add-Item2 $f reg 'Open big folders faster' 'HKCU:\Software\Classes\Local Settings\Software\Microsoft\Windows\Shell\Bags\AllFolders\Shell|FolderType|s:NotSpecified' 'Windows stops guessing a layout for each folder'
    Add-Item2 $f reg 'Details on blue screens' "$ccs\Control\CrashControl|DisplayParameters|1" 'Makes a crash easier to look up'
    Add-Item2 $f reg 'Num Lock on at sign-in' 'HKCU:\Control Panel\Keyboard|InitialKeyboardIndicators|s:2' 'For your account'
    Add-Item2 $f reg 'Allow long file paths' "$ccs\Control\FileSystem|LongPathsEnabled|1" 'Helps mods and developer tools'
    Add-Item2 $f reg 'Hide Recommended in Start' "$pol\Windows\Explorer|HideRecommendedSection|1",'HKLM:\SOFTWARE\Microsoft\PolicyManager\current\device\Start|HideRecommendedSection|1','HKLM:\SOFTWARE\Microsoft\PolicyManager\current\device\Education|IsEducationEnvironment|1' 'Windows then acts like a school PC; lock screen pictures stop'

    Add-Item2 $f reg 'Seconds in the taskbar clock' "$adv|ShowSecondsInSystemClock|1" 'Uses a tiny bit more power'
    Add-Item2 $f reg 'Taskbar buttons with names, never combined' "$adv|TaskbarGlomLevel|2","$adv|MMTaskbarGlomLevel|2" 'Every window gets its own button'
    Add-Item2 $f reg 'Start lists all apps by name' "$cv\Start|AllAppsViewMode|2" 'Instead of groups; needs a recent Windows 11'
    Add-Item2 $f reg 'Drive letters before drive names' "$cv\Explorer|ShowDriveLettersFirst|4" 'Shows (C:) Windows instead of Windows (C:)'
    Add-Item2 $f reg 'File Explorer does not wait in the background' "$adv|ShouldPrelaunchFileExplorer|0" 'Uses less memory; the first window opens a bit slower'
    Add-Item2 $f reg 'Graphics card plans its own work' "$ccs\Control\GraphicsDrivers|HwSchMode|2" 'Can lower delay in games; for newer graphics cards'
    Add-Item2 $f dxpref 'Smoother games in a window' 'SwapEffectUpgradeEnable' 'Less delay in DirectX 10 and 11 games that do not run full screen'
    Add-Item2 $f dxpref 'Variable refresh rate for more games' 'VRROptimizeEnable' 'Only does something if your screen supports it'
    Add-Item2 $f pua 'Block unwanted programs' 'unwanted programs' 'Windows Defender stops adware and bundled junk' "$env:ProgramFiles\Windows Defender\MpCmdRun.exe"
    Add-Item2 $f reg 'Taskbar click opens the last window' "$adv|LastActiveClick|1" 'When a program has several windows open'
    Add-Item2 $f reg 'No power saving for background programs' "$ccs\Control\Power\PowerThrottling|PowerThrottlingOff|1" 'For desktops; uses more power'
    Add-Item2 $f reg 'Hide the taskbar search box' "$cv\Search|SearchboxTaskbarMode|0" 'Press the Windows key and type instead'
    Add-Item2 $f reg 'Always show scroll bars' 'HKCU:\Control Panel\Accessibility|DynamicScrollbars|0' 'They no longer shrink away'
    Add-Item2 $f reg 'Sharp sign-in picture' "$pol\Windows\System|DisableAcrylicBackgroundOnLogon|1" 'No blur behind the password box'
    Add-Item2 $f reg 'No startup sound' "$pp\System|DisableStartupSound|1" 'Windows starts silently'
    Add-Item2 $f reg 'Clock that agrees with Linux' "$ccs\Control\TimeZoneInformation|RealTimeIsUniversal|1" 'Only if you also start Linux on this PC'
    Add-Item2 $f reg 'Battery percentage on the taskbar' "$adv|IsBatteryPercentageEnabled|1" 'Next to the battery icon'
    Add-Item2 $f reg 'Smaller taskbar buttons' "$adv|TaskbarSmallIcons|1" 'More room for windows'
    Add-Item2 $f reg 'Detailed startup and shutdown messages' "$pp\System|VerboseStatus|1" 'Shows what Windows is waiting for'

    # ---- Weakens security: never in a preset, asked about separately
    $w = 'Weakens security'
    # ---- Desktop and files
    $d = 'Desktop and files'; $ex = "$cv\Explorer"; $desk = "$ex\HideDesktopIcons\NewStartPanel"; $deskKey = 'HKCU:\Control Panel\Desktop'
    Add-Item2 $d reg 'Show hidden files' "$adv|Hidden|1" 'Protected system files stay hidden'
    Add-Item2 $d reg 'Tick boxes on files' "$adv|AutoCheckSelect|1" 'Select several files without the keyboard'
    Add-Item2 $d reg 'Ask before deleting files' "$cv\Policies\Explorer|ConfirmFileDelete|1" 'Stops files going to the Recycle Bin by accident'
    Add-Item2 $d reg 'Full-quality wallpaper' "$deskKey|JPEGImportQuality|100" 'Set your picture again afterwards; Windows normally squeezes it'
    Add-Item2 $d reg 'Taskbar shows only windows on that screen' "$adv|MMTaskbarMode|2" 'For two or more screens'
    Add-Item2 $d reg 'Turn off window snapping' "$deskKey|WindowArrangementActive|s:0" 'Windows no longer jump into place at the screen edge'
    Add-Item2 $d reg 'Print Screen works as a normal key' 'HKCU:\Control Panel\Keyboard|PrintScreenKeyForSnippingEnabled|0' 'Copies the screen instead of opening Snipping Tool; Win+Shift+S still opens it'
    Add-Item2 $d reg 'Reopen apps after a restart' 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Winlogon|RestartApps|1' 'Only apps that support it'
    Add-Item2 $d reg 'Keep the default printer you choose' 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Windows|LegacyDefaultPrinterMode|1' 'Windows stops switching to the printer you used last'
    Add-Item2 $d capslock 'Turn off the Caps Lock key' 'Caps Lock' 'No more accidental capitals; needs a restart'
    foreach ($x in @('This PC', '{20D04FE0-3AEA-1069-A2D8-08002B30309D}'), @('Control Panel', '{5399E694-6CE5-4D6C-8FCE-1D8870FDCBA0}'), @('your user folder', '{59031a47-3f72-44a7-89c5-5595fe6b30ee}'), @('Network', '{F02C1A0D-BE21-4350-88B0-7367FC96EF3C}')) {
        Add-Item2 $d reg "Show $($x[0]) on the desktop" "$desk|$($x[1])|0" 'Adds the icon'
    }
    Add-Item2 $d reg 'Hide the Recycle Bin on the desktop' "$desk|{645FF040-5081-101B-9F08-00AA002F954E}|1" 'It keeps working; find it by typing Recycle Bin in File Explorer'
    Add-Item2 $d reg 'Hide Network in File Explorer' 'HKCU:\Software\Classes\CLSID\{F02C1A0D-BE21-4350-88B0-7367FC96EF3C}|System.IsPinnedToNameSpaceTree|0' 'Only the entry on the left; shared folders keep working'
    Add-Item2 $d reg 'Hide OneDrive in File Explorer' 'HKCU:\Software\Classes\CLSID\{018D5C66-4533-4307-9B53-224DE2ED1FE6}|System.IsPinnedToNameSpaceTree|0' 'Only the entry on the left; syncing goes on' 'HKCU:\Software\Classes\CLSID\{018D5C66-4533-4307-9B53-224DE2ED1FE6}'
    Add-Item2 $d dropkey 'Show USB drives only once' @('SOFTWARE', 'SOFTWARE\WOW6432Node' | ForEach-Object { "HKLM:\$_\Microsoft\Windows\CurrentVersion\Explorer\Desktop\NameSpace\DelegateFolders\{F5FB2C77-0E2F-4A16-A381-3E560C68BC83}" }) 'File Explorer lists them twice on the left'
    Add-Item2 $d reg 'Full path in File Explorer tabs' "$ex\CabinetState|FullPath|1" 'Shows where a folder is, not only its name'
    Add-Item2 $d reg 'Each File Explorer window on its own' "$adv|SeparateProcess|1" 'One stuck window no longer freezes the desktop; uses a little more memory'
    Add-Item2 $d reg 'No "Shortcut" in the names of new shortcuts' "$ex\NamingTemplates|ShortcutNameTemplate|s:`"%s.lnk`"" 'Only for shortcuts you make from now on'
    Add-Item2 $d reg 'No arrows on shortcuts' "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Shell Icons|29|s:$env:SystemRoot\System32\shell32.dll,-50" 'Shortcuts then look like real files; needs a restart'
    Add-Item2 $d reg 'No arrows on compressed files' "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Shell Icons|179|s:$env:SystemRoot\System32\shell32.dll,-50" 'Hides the two blue arrows; needs a restart'
    Add-Item2 $d reg 'No "look for an app in the Store"' "$pol\Windows\Explorer|NoUseStoreOpenWith|1" 'When you open a file no program knows'
    Add-Item2 $d reg 'Skip the welcome animation for new accounts' "$pp\System|EnableFirstLogonAnimation|0" 'New accounts reach the desktop sooner'
    Add-Item2 $d reg 'Your colour on the taskbar and title bars' "$cv\Themes\Personalize|ColorPrevalence|1", 'HKCU:\Software\Microsoft\Windows\DWM|ColorPrevalence|1' 'Uses the accent colour you picked in Settings; the taskbar needs dark mode'
    Add-Item2 $d reg 'Old Windows Photo Viewer as a choice' @('.jpg', '.jpeg', '.jpe', '.jfif', '.png', '.bmp', '.dib', '.gif' | ForEach-Object { "HKLM:\SOFTWARE\Microsoft\Windows Photo Viewer\Capabilities\FileAssociations|$_|s:PhotoViewer.FileAssoc.Tiff" }) 'Adds it to Open with; you pick it yourself' "$env:ProgramFiles\Windows Photo Viewer\PhotoViewer.dll"
    Add-Item2 $d reg 'Small crash files' "$ccs\Control\CrashControl|CrashDumpEnabled|3" 'A blue screen then saves less than 1 MB instead of up to several GB'
    # ---- Stronger security
    $m = 'Stronger security'
    Add-Item2 $m netprot 'Block dangerous websites in every program' 'network protection' 'Windows Defender does this in Edge only; needs Defender as your antivirus'
    Add-Item2 $m reg 'Protect sign-in passwords' "$ccs\Control\Lsa|RunAsPPL|2", "$ccs\Control\Lsa|RunAsPPLBoot|2" 'Keeps other programs out of the part that holds them; very old card readers or VPNs may stop'
    Add-Item2 $m addfeature 'Windows Sandbox for trying programs' 'Containers-DisposableClientVM' 'A throwaway Windows in a window; can lower FPS and upset some anti-cheats'
    Add-Item2 Deep reg 'Hidden network shares of whole drives' "$ccs\Services\LanmanServer\Parameters|AutoShareWks|0" 'C$ and similar; folders you share yourself are not affected'
    # ---- More AI switches
    $office = 'HKCU:\Software\Microsoft\Office\16.0'; $paths = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths'
    Add-Item2 'You decide' reg 'Copilot in Word, Excel, PowerPoint and OneNote' "$office\Word\Options|EnableCopilot|0", "$office\Excel\Options|EnableCopilot|0", "$office\PowerPoint\Options|Enable Copilot in Settings|0", "$office\OneNote\Options\Copilot|CopilotEnabled|0", "$office\OneNote\Options\Copilot|CopilotNotebooksEnabled|0", "$office\OneNote\Options\Copilot|CopilotSkittleEnabled|0" 'Close these programs first' "$paths\WINWORD.EXE", "$paths\EXCEL.EXE", "$paths\POWERPNT.EXE", "$paths\ONENOTE.EXE"
    Add-Item2 'You decide' reg 'Copilot in the Edge address bar and new tabs' @('CopilotAddressBarSuggestionsEnabled|0', 'CopilotNewTabPageEnabled|0', 'ShareBrowsingHistoryWithCopilotSearchAllowed|0', 'M365LinksAutoOpenCopilotEnabled|0', 'CopilotCoworkToolActionsEnabled|0', 'AIGenThemesEnabled|0', 'BuiltInAIAPIsEnabled|0', 'GenAILocalFoundationalModelSettings|1' | ForEach-Object { "$pol\Edge|$_" }) 'Also stops Edge downloading its own AI model' "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe"
    Add-Item2 'You decide' reg 'Copilot on the taskbar' "$adv|TaskbarCompanion|0", "$adv|ShowCopilotNudges|0", "$adv|CopilotPWAPin|0" 'Also its pop-ups and suggestions'

    Add-Item2 $w reg 'Memory integrity (VBS)' "$ccs\Control\DeviceGuard|EnableVirtualizationBasedSecurity|0","$ccs\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity|Enabled|0" 'Can add FPS; bad drivers get in easier, some anti-cheats need it on'
    Add-Item2 $w reg 'CPU fixes for Spectre and Meltdown' "$ccs\Control\Session Manager\Memory Management|FeatureSettingsOverride|3","$ccs\Control\Session Manager\Memory Management|FeatureSettingsOverrideMask|3" 'Mostly helps old CPUs; programs could read secrets from memory'
    Add-Item2 $w reg 'Automatic drive encryption' "$ccs\Control\BitLocker|PreventDeviceEncryption|1" 'A stolen drive can be read; does not decrypt a drive'
    Add-Item2 $w reg 'Monthly malware check from Windows Update' "$pol\MRT|DontOfferThroughWUAU|1" 'Windows Defender keeps running'
}

# ---- Small wrappers around Windows, so the tests can replace them
# One refused question must not stop the whole scan; what could not be read is shown to the user.
function Read-Part($What, [scriptblock]$Ask) {
    try { & $Ask } catch { $script:ScanNotes += "$What ($($_.Exception.Message.Trim()))" }
}
# Windows needs a second or two for these lists, so they are asked in the background while the window opens.
# The three DISM lists stay in one queue, because DISM answers one question at a time.
$script:Asked = $null
function Start-Questions {
    if ($script:Asked) { return }
    $code = @{ features = 'Get-CimInstance Win32_OptionalFeature -Property Name, InstallState | ForEach-Object { "$($_.InstallState)|$($_.Name)" }' }
    if (Test-Admin) {
        $code.dism = '$a = @{}; $e = @{}
            foreach ($q in @("addons", { Get-WindowsCapability -Online | ForEach-Object { "$($_.State)|$($_.Name)" } }), @("newapps", { Get-AppxProvisionedPackage -Online | ForEach-Object DisplayName }), @("reserved", { Get-WindowsReservedStorageState | Out-String })) {
                try { $a[$q[0]] = @(& $q[1]) } catch { $e[$q[0]] = $_.Exception.Message } }
            @{ Answer = $a; Error = $e }'
    }
    $script:Asked = @{}
    foreach ($k in $code.Keys) { $ps = [PowerShell]::Create(); [void]$ps.AddScript('$ErrorActionPreference = "Stop"; ' + $code[$k]); $script:Asked[$k] = @{ Shell = $ps; Job = $ps.BeginInvoke() } }
}
function Get-Answer($Name) {
    $a = $script:Asked[$Name]
    try {
        while (-not $a.Job.IsCompleted) { Step-Window; Start-Sleep -Milliseconds 10 }
        $a.Shell.EndInvoke($a.Job)
    } catch { $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }; throw $e.Message } finally { $a.Shell.Dispose() }
}
# $NoNew leaves out the apps for new accounts, which the big check asks for in the background.
function Get-InstalledAppNames([switch]$NoNew) {
    @(Get-AppxPackage | ForEach-Object Name)
    if (Test-Admin) {
        Read-Part 'apps of other accounts' { Get-AppxPackage -AllUsers | Where-Object { $_.PackageUserInformation.InstallState -contains 'Installed' } | ForEach-Object Name }
        if (-not $NoNew) { Read-Part 'apps for new accounts' { Get-AppxProvisionedPackage -Online | ForEach-Object DisplayName } }
    }
}
function Remove-StoreApp($Name) {
    # Stop new accounts getting it. Some PCs refuse this part; the app still goes from existing accounts.
    try { Get-AppxProvisionedPackage -Online | Where-Object { $_.DisplayName -eq $Name } | ForEach-Object { [void](Remove-AppxProvisionedPackage -Online -PackageName $_.PackageName) } } catch { }
    if ($Name -eq 'MicrosoftWindows.Client.CoreAI') {
        # Windows only lets this one go once it is marked as end of life for the account.
        $sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
        Get-AppxPackage -Name $Name | ForEach-Object { [void](New-Item "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Appx\AppxAllUserStore\EndOfLife\$sid\$($_.PackageFullName)" -Force) }
    }
    Get-AppxPackage -AllUsers -Name $Name | Where-Object { $_.Name -eq $Name } | ForEach-Object { Remove-AppxPackage -Package $_.PackageFullName -AllUsers }
}
function Get-ServiceStart($Name) {
    $key = "HKLM:\SYSTEM\CurrentControlSet\Services\$Name"
    $start = Get-RegValue $key 'Start'
    if ($null -eq $start) { return $null }
    switch ($start) { 2 { if ((Get-RegValue $key 'DelayedAutostart') -eq 1) { 'delayed-auto' } else { 'auto' } } 3 { 'demand' } 4 { 'disabled' } default { 'system' } }
}
function Set-ServiceStart($Name, $Start) {
    if ($Start -notin 'auto','delayed-auto','demand','disabled') { throw "Bad start type '$Start'" }
    $out = & "$env:SystemRoot\System32\sc.exe" config $Name start= $Start
    if ($LASTEXITCODE -ne 0) { throw "Windows refused to change ${Name}: $($out -join ' ')" }
    if ($Start -eq 'disabled') { Stop-Service -Name $Name -Force -NoWait -ErrorAction SilentlyContinue -WarningAction SilentlyContinue }
}
function Get-TaskEnabled($Path) {
    # Asking the scheduler directly is about 50 times faster than Get-ScheduledTask.
    if (-not $script:TaskService) { $script:TaskService = New-Object -ComObject Schedule.Service; $script:TaskService.Connect() }
    try { [bool]$script:TaskService.GetFolder((Split-Path $Path)).GetTask((Split-Path $Path -Leaf)).Enabled } catch { $null }
}
function Set-TaskEnabled($Path, $On) {
    $a = @{ TaskPath = (Split-Path $Path).TrimEnd('\') + '\'; TaskName = Split-Path $Path -Leaf }
    if ($On) { [void](Enable-ScheduledTask @a) } else { [void](Disable-ScheduledTask @a) }
}
# A setting is written path|name|value. Values starting with s: are text, all others are numbers.
# An empty name means the key's default value.
function Split-Setting($Target) {
    $p, $n, $v = $Target -split '\|'
    if ($v -like 's:*') { $v = $v.Substring(2) } else { $v = [int]$v }
    $p; $n; $v
}
function Get-RegValue($Path, $Name) {
    $full = $Path -replace '^HKCU:', 'HKEY_CURRENT_USER' -replace '^HKLM:', 'HKEY_LOCAL_MACHINE'
    [Microsoft.Win32.Registry]::GetValue($full, $Name, $null)
}
function Set-RegValue($Path, $Name, $Value) {
    $prop = if ($Name) { $Name } else { '(default)' }
    if ($null -eq $Value) {
        if ($null -eq (Get-RegValue $Path $Name)) { return }
        if ($Name) { Remove-ItemProperty -LiteralPath $Path -Name $Name; return }
        # PowerShell cannot remove a default value, so ask .NET.
        $root = if ($Path -like 'HKCU:*') { [Microsoft.Win32.Registry]::CurrentUser } else { [Microsoft.Win32.Registry]::LocalMachine }
        $key = $root.OpenSubKey($Path.Substring(6), $true)
        try { $key.DeleteValue('') } finally { $key.Close() }
        return
    }
    if (-not (Test-Path -LiteralPath $Path)) { [void](New-Item -Path $Path -Force) }
    if ($Value -is [string]) { Set-ItemProperty -LiteralPath $Path -Name $prop -Value $Value -Type String }
    else { [void](New-ItemProperty -LiteralPath $Path -Name $prop -Value ([int]$Value) -PropertyType DWord -Force) }
}
function Remove-EmptyKey($Path) {
    $k = Get-Item -LiteralPath $Path -ErrorAction SilentlyContinue
    if ($k -and $k.ValueCount -eq 0 -and $k.SubKeyCount -eq 0) { Remove-Item -LiteralPath $Path }
}

$script:FastPlan = '5b7d1f0e-3c52-4e0a-9d43-2a6f0c81b7e4'
function Get-PowerPlan { if ("$(& powercfg.exe /getactivescheme)" -match '[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}') { $Matches[0].ToLower() } }
function Set-PowerPlan($Guid) {
    if ($Guid -notmatch '^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$') { throw 'Bad power plan id' }
    if ($Guid -eq $script:FastPlan -and "$(& powercfg.exe /list)" -notmatch $script:FastPlan) {
        # Windows ships Ultimate Performance hidden; this makes our own copy of it.
        [void](& powercfg.exe /duplicatescheme e9a42b02-d5df-448d-aa00-03f14749eb61 $script:FastPlan)
        if ($LASTEXITCODE) { throw 'Windows does not offer this power plan here' }
    }
    [void](& powercfg.exe /setactive $Guid); if ($LASTEXITCODE) { throw 'powercfg failed' }
}
# ---- Scan
function Update-Scan {
    $script:ScanNotes = @(); Start-Questions
    try {
        $script:Apps = @(Get-InstalledAppNames -NoNew)
        Read-SavedValues; $script:Pua = Get-PuaState; Update-OtherServices; $script:NetProt = Get-NetProtection; Update-MenuItems
        $script:Capabilities = @(); $script:CapabilitiesOff = @(); $script:Reserved = $false; $script:ReservedOff = $false; $script:MemoryOff = $false
        if (Test-Admin) {
            $script:MemoryOff = (Read-Part 'memory compression' { (Get-MMAgent).MemoryCompression }) -eq $false
            $d = Read-Part 'Windows add-ons' { Get-Answer 'dism' }
            foreach ($x in @('addons', 'Windows add-ons'), @('newapps', 'apps for new accounts'), @('reserved', 'reserved storage')) { if ($d -and $d.Error[$x[0]]) { $script:ScanNotes += "$($x[1]) ($($d.Error[$x[0]].Trim()))" } }
            if ($d) {
                $script:Apps += @($d.Answer.newapps | Where-Object { $_ })
                $script:Capabilities = @($d.Answer.addons -like 'Installed|*' -replace '^Installed\|'); $script:CapabilitiesOff = @($d.Answer.addons -like 'NotPresent|*' -replace '^NotPresent\|')
                $state = "$($d.Answer.reserved)"; $script:Reserved = $state -match 'enabled'; $script:ReservedOff = $state -match 'disabled'
                # The answer is a sentence in the language of Windows, so otherwise ask the registry.
                if ($state.Trim() -and -not $script:Reserved -and -not $script:ReservedOff) { $on = (Get-RegValue 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\ReserveManager' 'ShippedWithReserves') -eq 1; $script:Reserved = $on; $script:ReservedOff = -not $on }
            }
        }
        $all = @(Read-Part 'Windows features' { Get-Answer 'features' })
        $script:Features = @($all -like '1|*' -replace '^1\|'); $script:FeaturesOff = @($all -like '2|*' -replace '^2\|')
    } finally { $script:Asked = $null }
}
# 0 is off, 1 is on, 2 only reports. Nothing when another antivirus is in charge.
function Get-PuaState { try { [int](Get-CimInstance -Namespace root/Microsoft/Windows/Defender -ClassName MSFT_MpPreference -Property PUAProtection -ErrorAction Stop).PUAProtection } catch { $null } }
function Set-PuaState([int]$State) { if ($State -notin 0, 1, 2) { throw 'Bad value' }; Set-MpPreference -PUAProtection $State; $script:Pua = Get-PuaState; if ($script:Pua -ne $State) { throw 'Windows Defender kept its own setting' } }
# Windows keeps several graphics choices in one line of text, such as "AutoHDREnable=1;VRROptimizeEnable=0;". The others must survive.
$script:DxKey = 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'
function Get-DxPref($Name) { $m = [regex]::Match("$(Get-RegValue $script:DxKey 'DirectXUserGlobalSettings')", "(?:^|;)\s*$Name=([^;]*)"); if ($m.Success) { $m.Groups[1].Value } }
function Set-DxPref($Name, $Value) {
    if ($Name -notin 'SwapEffectUpgradeEnable', 'VRROptimizeEnable' -or ($null -ne $Value -and "$Value" -notin '0', '1')) { throw 'Bad value' }
    $parts = @("$(Get-RegValue $script:DxKey 'DirectXUserGlobalSettings')" -split ';' | Where-Object { $_.Trim() -and $_ -notmatch "^\s*$Name=" }); if ($null -ne $Value) { $parts += "$Name=$Value" }
    Set-RegValue $script:DxKey 'DirectXUserGlobalSettings' $(if ($parts) { ($parts -join ';') + ';' } else { $null })
}
# Network protection of Windows Defender: 0 off, 1 on, 2 only reports.
function Get-NetProtection { try { [int](Get-CimInstance -Namespace root/Microsoft/Windows/Defender -ClassName MSFT_MpPreference -Property EnableNetworkProtection -ErrorAction Stop).EnableNetworkProtection } catch { $null } }
function Set-NetProtection([int]$State) { if ($State -notin 0, 1, 2) { throw 'Bad value' }; Set-MpPreference -EnableNetworkProtection $State; $script:NetProt = Get-NetProtection; if ($script:NetProt -ne $State) { throw 'Windows Defender kept its own setting' } }
# Windows can swap keys through one binary value. A map somebody else made is left alone.
$script:KeyMap = 'HKLM:\SYSTEM\CurrentControlSet\Control\Keyboard Layout'
$script:NoCaps = '00-00-00-00-00-00-00-00-02-00-00-00-00-00-3A-00-00-00-00-00'
function Get-KeyMap { $v = [Microsoft.Win32.Registry]::GetValue(($script:KeyMap -replace '^HKCU:', 'HKEY_CURRENT_USER' -replace '^HKLM:', 'HKEY_LOCAL_MACHINE'), 'Scancode Map', $null); if ($v -is [byte[]]) { [BitConverter]::ToString($v) } elseif ($null -ne $v) { 'other' } else { '' } }
function Set-CapsLock([bool]$Works) {
    $now = Get-KeyMap; if ($now -notin '', $script:NoCaps) { throw 'Another program already changed your keys, so this was left alone' }
    if ($Works) { if ($now) { Remove-ItemProperty -LiteralPath $script:KeyMap -Name 'Scancode Map' } }
    else { [void](New-ItemProperty -LiteralPath $script:KeyMap -Name 'Scancode Map' -PropertyType Binary -Value ([byte[]]@($script:NoCaps -split '-' | ForEach-Object { [Convert]::ToByte($_, 16) })) -Force) }
}
# ---- Right-click menu
# Handlers are turned off through Windows' own list of blocked extensions, simple commands through LegacyDisable. Nothing is deleted.
$script:MenuRoots = 'HKLM:\SOFTWARE\Classes', 'HKCU:\Software\Classes'
$script:MenuBlocked = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Shell Extensions\Blocked'
$script:MenuPackages = 'HKCU:\Software\Classes\Local Settings\Software\Microsoft\Windows\CurrentVersion\AppModel\Repository\Packages'
$script:MenuPlaces = '*', 'AllFilesystemObjects', 'Directory', 'Directory\Background', 'Folder', 'Drive', 'DesktopBackground', 'LibraryFolder'
# Parts of Windows itself that people often want gone.
$script:MenuKnown = @(
    @('Cast to Device', '{7AD84985-87B4-4a16-BE58-8B72A5B390F7}'), @('Give access to', '{f81e9010-6ea4-11ce-a7ff-00aa003ca9f6}'), @('Include in library', '{3dad6c5d-2167-4cae-9914-f99e41c12cfa}')
    @('Restore previous versions', '{596AB062-B4D2-4215-9F74-E9109B0A8153}'), @('Share', '{e2bf9676-5f8f-435c-97eb-11607a5bedf7}'), @('Troubleshoot compatibility', '{1d27f844-3a1f-4410-85ac-14651078412d}')
    @('Scan with Microsoft Defender', '{09A47860-11B0-4DA5-AFA5-26D86198A780}'), @('NVIDIA Control Panel', '{3D1975AF-48C6-4f8e-A182-BE0E08FA86A9}'), @('Ask Copilot', '{CB3B0003-8088-4EDE-8769-8B354AB2FF8C}')
    @('Extract All and other ZIP commands', '{b8cdcb65-b1bf-4b42-9428-1dfdb7ee92af}', '{BD472F60-27FA-11cf-B8B4-444553540000}', '{EE07CEF5-3441-4CFB-870A-4002C724783A}', '{D12E3394-DE4B-4777-93E9-DF0AC88F8584}')
)
# Straight from .NET: PowerShell's own registry commands are very slow around the key named *.
function Open-RegKey($Path) { $root = if ($Path -like 'HKCU:*') { [Microsoft.Win32.Registry]::CurrentUser } else { [Microsoft.Win32.Registry]::LocalMachine }; try { $root.OpenSubKey($Path.Substring(6)) } catch { } }
function Test-RegKey($Path) { $k = Open-RegKey $Path; if ($k) { $k.Close(); $true } else { $false } }
function Get-RegKids($Path) { $k = Open-RegKey $Path; if ($k) { try { $k.GetSubKeyNames() } finally { $k.Close() } } }
function Test-MenuTarget($Target) { $Target -match '^clsid:\{[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}\}$' -or ($Target -match '^verb:HK(LM|CU):\\[^|]+\\shell\\[^\\|]+$' -and @($script:MenuRoots | Where-Object { $Target.Substring(5).StartsWith("$_\", [StringComparison]::OrdinalIgnoreCase) }).Count) }
function Get-MenuOn($Target) {
    if ($Target -like 'clsid:*') { return $null -eq (Get-RegValue $script:MenuBlocked $Target.Substring(6)) }
    $k = $Target.Substring(5); (Test-RegKey $k) -and $null -eq (Get-RegValue $k 'LegacyDisable')
}
function Set-MenuOn($Target, [bool]$On) {
    if (-not (Test-MenuTarget $Target)) { throw 'Bad right-click entry' }
    if ($Target -like 'clsid:*') { Set-RegValue $script:MenuBlocked $Target.Substring(6) $(if ($On) { $null } else { '' }) }
    else {
        $p = $Target.Substring(5); $root = if ($p -like 'HKCU:*') { [Microsoft.Win32.Registry]::CurrentUser } else { [Microsoft.Win32.Registry]::LocalMachine }
        $k = $root.OpenSubKey($p.Substring(6), $true); if (-not $k) { return }
        try { if ($On) { $k.DeleteValue('LegacyDisable', $false) } else { $k.SetValue('LegacyDisable', '') } } finally { $k.Close() }
    }
}
function Get-MenuEntries {
    $list = [ordered]@{}; $win = "$env:SystemRoot\"; $known = @{}
    $add = { param($name, $who, $target) if (-not $list.Contains($name)) { $list[$name] = @{ Who = $who; Targets = @() } }; if ($target -notin $list[$name].Targets) { $list[$name].Targets += $target } }
    foreach ($m in $script:MenuKnown) { foreach ($c in $m[1..9] | Where-Object { $_ }) {
        $known[$c] = 1; if (@($script:MenuRoots | Where-Object { Test-RegKey "$_\CLSID\$c" }).Count -or -not (Get-MenuOn "clsid:$c")) { & $add $m[0] $(if ($m[0] -like 'NVIDIA*') { 'From your graphics driver' } else { 'Part of Windows' }) "clsid:$c" } } }
    foreach ($root in $script:MenuRoots) {
        if ($script:SkipUserSettings -and $root -like 'HKCU:*') { continue }
        foreach ($p in $script:MenuPlaces) {
            foreach ($h in @(Get-RegKids "$root\$p\shellex\ContextMenuHandlers")) {
                $id = if ($h -match '^\{') { $h } else { "$(Get-RegValue "$root\$p\shellex\ContextMenuHandlers\$h" '')".Trim() }
                if (-not (Test-MenuTarget "clsid:$id") -or $known.ContainsKey($id)) { continue }
                $dll = foreach ($r in $script:MenuRoots) { $x = Get-RegValue "$r\CLSID\$id\InprocServer32" ''; if ($x) { [Environment]::ExpandEnvironmentVariables("$x").Trim('" '); break } }
                if (-not $dll -or $dll -notmatch '^[A-Za-z]:\\' -or $dll.StartsWith($win, [StringComparison]::OrdinalIgnoreCase)) { continue }
                $v = try { [Diagnostics.FileVersionInfo]::GetVersionInfo($dll) } catch { }
                $name = if ("$($v.ProductName)".Trim()) { "$($v.ProductName)".Trim() } elseif ($h -notmatch '^\{') { $h } else { [IO.Path]::GetFileNameWithoutExtension($dll) }
                & $add $name "$($v.CompanyName)".Trim() "clsid:$id"
            }
            foreach ($c in @(Get-RegKids "$root\$p\shell")) {
                $key = "$root\$p\shell\$c"; $cmd = "$(Get-RegValue "$key\command" '')"
                # A menu with commands inside it has no command of its own, only a picture.
                if (-not $cmd -and ($null -ne (Get-RegValue $key 'SubCommands') -or (Get-RegValue $key 'ExtendedSubCommandsKey'))) { $cmd = "$(Get-RegValue $key 'Icon')" -replace ',-?\d+$', '' }
                $file = "$(Get-ProgramPath $cmd)"; if ($file -notmatch '^[A-Za-z]:\\' -or $file.StartsWith($win, [StringComparison]::OrdinalIgnoreCase)) { continue }
                $name = @("$(Get-RegValue $key 'MUIVerb')", "$(Get-RegValue $key '')", $c | Where-Object { $_ -and $_ -notmatch '^@' })[0] -replace '&(?=.)', ''
                & $add $name $(try { "$([Diagnostics.FileVersionInfo]::GetVersionInfo($file).CompanyName)".Trim() } catch { '' }) "verb:$key"
            }
        }
    }
    # Store apps say in their own description file what they add.
    if (-not $script:SkipUserSettings) {
        $root = Get-Item -LiteralPath $script:MenuPackages -ErrorAction SilentlyContinue
        foreach ($n in @(if ($root) { $root.GetSubKeyNames() })) {
            $k = $root.OpenSubKey($n); $f = "$($k.GetValue('PackageRootFolder'))\AppxManifest.xml"; $k.Close()
            $x = try { if ([IO.File]::Exists($f)) { [IO.File]::ReadAllText($f) } } catch { }; if (-not $x -or $x.IndexOf('ContextMenu', [StringComparison]::OrdinalIgnoreCase) -lt 0) { continue }
            foreach ($m in [regex]::Matches($x, '(?is)<\w+:Verb\s[^>]*?Clsid="\{?([0-9a-f-]{36})\}?"')) { $id = "{$($m.Groups[1].Value)}"; if (-not $known.ContainsKey($id)) { & $add ($n -replace '_.*$', '' -replace '^[^.]+\.', '' -replace '^Windows\.?(?=[A-Z])', '') 'Store app' "clsid:$id" } }
        }
    }
    foreach ($n in $list.Keys) { [pscustomobject]@{ Name = $n; Who = $list[$n].Who; Targets = $list[$n].Targets } }
}
function Update-MenuItems {
    foreach ($i in @($script:Catalog | Where-Object Kind -eq 'ctxmenu')) { $script:Catalog.Remove($i) }
    foreach ($x in @(Read-Part 'right-click menu' { Get-MenuEntries })) { Add-Item2 'Right-click menu' ctxmenu "Hide $($x.Name)" $x.Targets $(if ($x.Who) { $x.Who } else { 'Added by a program' }) }
}
# ---- Services of programs you installed
$script:KeepServices = 'anti-?virus|malware|security|defender|firewall|endpoint|avast|avira|bitdefender|kaspersky|mcafee|norton|symantec|gen digital|sophos|trend ?micro|f-secure|webroot|crowdstrike|sentinel|panda|vpn|wireguard|tailscale|zerotier|mullvad|warp|anti-?cheat|vanguard|riot|battleye|faceit|nvidia|radeon|advanced micro|realtek|audio|bluetooth|touchpad|synaptics|fingerprint|vmware|virtualbox|docker|postgres|mysql|mariadb|backup|veeam|acronis|macrium|driver|encrypt|password|smart ?card|remote|teamviewer|anydesk|\b(avg|eset|amd|intel|sql|elan|hp|dell|lenovo|asus|acer|msi)\b'
# Only what starts by itself. Everything inside the Windows folder belongs to Windows or to your hardware and is left out.
$script:ServiceKey = 'HKLM:\SYSTEM\CurrentControlSet\Services'
function Get-OtherServices {
    $root = Get-Item -LiteralPath $script:ServiceKey; $mine = @($script:Catalog | Where-Object Kind -eq 'svc' | ForEach-Object Targets)
    $needed = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase); $found = @()
    foreach ($n in $root.GetSubKeyNames()) {
        try { $k = $root.OpenSubKey($n) } catch { continue }; if (-not $k) { continue }
        try {
            foreach ($d in $k.GetValue('DependOnService')) { if ($d) { [void]$needed.Add("$d") } }
            if ($k.GetValue('Type') -notin 16, 32, 272, 288 -or ($k.GetValue('Start') -ne 2 -and -not $script:Saved.ContainsKey($n)) -or $n -in $mine) { continue }
            $file = "$(Get-ProgramPath "$($k.GetValue('ImagePath'))")"
            if ($file -notmatch '^[A-Za-z]:\\' -or $file.StartsWith("$env:SystemRoot\", [StringComparison]::OrdinalIgnoreCase)) { continue }
            $maker = try { [Diagnostics.FileVersionInfo]::GetVersionInfo($file).CompanyName } catch { }
            $show = try { (New-Object ServiceProcess.ServiceController $n).DisplayName } catch { }; if (-not $show) { $show = $n }
            if ($maker -match '^Microsoft' -or "$n $show $maker" -match $script:KeepServices) { continue }
            $found += [pscustomobject]@{ Name = $n; Show = $show; Maker = "$maker".Trim() }
        } finally { $k.Close() }
    }
    $root.Close(); $found | Where-Object { -not $needed.Contains($_.Name) } | Sort-Object Show
}
function Update-OtherServices {
    foreach ($i in @($script:Catalog | Where-Object Kind -eq 'bgsvc')) { $script:Catalog.Remove($i) }
    foreach ($x in @(Read-Part 'services of other programs' { Get-OtherServices })) {
        Add-Item2 'Other services' bgsvc $x.Show $x.Name $(if ($x.Maker) { "By $($x.Maker). Updates may wait until you open the program" } else { 'Updates may wait until you open the program' }); $script:Catalog[$script:Catalog.Count - 1].Id = "bgsvc/$($x.Name)"
    }
}
function Test-Protected($Kind, $Target) {
    ($Kind -eq 'bgsvc' -and $Target -match $script:ProtectedServices) -or ($Kind -eq 'svc' -and $Target -match $script:ProtectedServices) -or ($Kind -eq 'app' -and $Target -match $script:ProtectedApps)
}
# The parts of an item that still need changing on this PC.
function Get-Pending($Item) {
    if (-not (Test-Fits $Item)) { return }
    if ($Item.Requires.Count -and -not ($Item.Requires | Where-Object { Test-Path $_ })) { return }
    foreach ($t in $Item.Targets) {
        if (Test-Protected $Item.Kind $t) { continue }
        $todo = switch ($Item.Kind) {
            'app'        { $script:Apps -contains $t }
            'svc'        { (Get-ServiceStart $t) -in 'auto','delayed-auto','demand' }
            'task'       { (Get-TaskEnabled $t) -eq $true }
            'feature'    { $script:Features -contains $t }
            'capability' { @($script:Capabilities | Where-Object { $_ -like "$t~*" }).Count -gt 0 }
            'hibernate'  { (Get-RegValue 'HKLM:\SYSTEM\CurrentControlSet\Control\Power' 'HibernateEnabled') -eq 1 }
            'cleanup'    { $true }
            'power'      { (Get-PowerPlan) -ne $script:FastPlan }
            'reserved'   { $script:Reserved }
            'pua'        { $script:Pua -in 0, 2 }
            'dxpref'     { -not $script:SkipUserSettings -and (Get-DxPref $t) -ne '1' }
            'bgsvc'      { (Get-ServiceStart $t) -in 'auto', 'delayed-auto' }
            'netprot'    { $script:NetProt -in 0, 2 }
            'addfeature' { $script:FeaturesOff -contains $t }
            'dropkey'    { Test-Path -LiteralPath $t }
            'capslock'   { (Get-KeyMap) -eq '' }
            'ctxmenu'    { Get-MenuOn $t }
            'reg'        {
                $p, $n, $v = Split-Setting $t
                if ($script:SkipUserSettings -and $p -like 'HKCU:*') { $false }
                else { try { $now = Get-RegValue $p $n; ($null -eq $now -or "$now" -ne "$v") -and -not ($n -like 'RunAsPPL*' -and $now -eq 1) } catch { $script:ScanNotes += "$n (Windows will not let this app read it)"; $false } }
            }
        }
        if ($todo) { $t }
    }
}

# ---- Change and undo. The old value is saved before each change.
function Invoke-Target($Item, $Target, $UndoFile) {
    if (Test-Protected $Item.Kind $Target) { throw "$Target is protected" }
    $old = switch ($Item.Kind) {
        'svc' { Get-ServiceStart $Target }
        'reg' { $p, $n, $v = Split-Setting $Target; Get-RegValue $p $n }
        'power' { Get-PowerPlan }
        'pua' { Get-PuaState }
        'dxpref' { Get-DxPref $Target }
        'bgsvc' { Get-ServiceStart $Target }
        'netprot' { Get-NetProtection }
        'dropkey' { "$(Get-RegValue $Target '')" }
        default { $null }
    }
    if ($null -eq $old) { $old = $null }  # PowerShell's "no output" would be saved as {} instead of null
    if ($Item.Kind -eq 'reg' -and $null -ne $old -and $old.GetType() -ne $v.GetType()) { throw 'Existing setting has an unexpected type, left alone' }
    if ($Item.Kind -ne 'cleanup') {
        Add-Content -LiteralPath $UndoFile -Encoding UTF8 -Value ([pscustomobject]@{ Id = $Item.Id; Target = $Target; Old = $old; NewKey = ($Item.Kind -eq 'reg' -and -not (Test-Path -LiteralPath $p)) } | ConvertTo-Json -Compress)
    }
    switch ($Item.Kind) {
        'app'        { Remove-StoreApp $Target }
        'svc'        { Set-ServiceStart $Target 'disabled' }
        'task'       { Set-TaskEnabled $Target $false }
        'reg'        { Set-RegValue $p $n $v }
        'feature'    { [void](Disable-WindowsOptionalFeature -Online -FeatureName $Target -NoRestart -WarningAction SilentlyContinue) }
        'capability' { Get-WindowsCapability -Online -Name "$Target~*" | Where-Object State -eq 'Installed' | ForEach-Object { [void](Remove-WindowsCapability -Online -Name $_.Name) } }
        'hibernate'  { & powercfg.exe /hibernate off; if ($LASTEXITCODE) { throw 'powercfg failed' } }
        'reserved'   { [void](Set-WindowsReservedStorageState -State Disabled) }
        'power'      { Set-PowerPlan $script:FastPlan }
        'pua'        { Set-PuaState 1 }
        'dxpref'     { Set-DxPref $Target '1' }
        'bgsvc'      { Set-ServiceStart $Target 'demand' }
        'netprot'    { Set-NetProtection 1 }
        'addfeature' { [void](Enable-WindowsOptionalFeature -Online -FeatureName $Target -All -NoRestart -WarningAction SilentlyContinue) }
        'dropkey'    { Remove-Item -LiteralPath $Target -Recurse }
        'capslock'   { Set-CapsLock $false }
        'ctxmenu'    { Set-MenuOn $Target $false }
        'cleanup'    { [void](& dism.exe /Online /Cleanup-Image /StartComponentCleanup /NoRestart); if ($LASTEXITCODE -notin 0, 3010) { throw "DISM failed ($LASTEXITCODE)" } }
    }
}
function Undo-Record($Rec) {
    # Only things in this program's own list can be changed, so an edited undo file cannot aim elsewhere.
    $item = $script:Catalog | Where-Object { $_.Id -eq $Rec.Id -and $_.Targets -contains $Rec.Target } | Select-Object -First 1
    if (-not $item -and $Rec.Id -like 'bgsvc/*' -and $null -eq (Get-ServiceStart $Rec.Target)) { return }  # that program was uninstalled
    if (-not $item -and $Rec.Id -like 'ctxmenu/*' -and (Test-MenuTarget $Rec.Target)) { Set-MenuOn $Rec.Target $true; return }  # so was this one
    if (-not $item) { throw "Unknown undo entry: $($Rec.Id)" }
    switch ($item.Kind) {
        'svc'        { Set-ServiceStart $Rec.Target $Rec.Old }
        'task'       { Set-TaskEnabled $Rec.Target $true }
        'reg'        { $p, $n, $v = Split-Setting $Rec.Target; Set-RegValue $p $n $Rec.Old; if ($Rec.NewKey) { Remove-EmptyKey $p } }
        'feature'    { [void](Enable-WindowsOptionalFeature -Online -FeatureName $Rec.Target -All -NoRestart -WarningAction SilentlyContinue) }
        'capability' { Get-WindowsCapability -Online -Name "$($Rec.Target)~*" | Where-Object State -ne 'Installed' | ForEach-Object { [void](Add-WindowsCapability -Online -Name $_.Name) } }
        'hibernate'  { & powercfg.exe /hibernate on; if ($LASTEXITCODE) { throw 'powercfg failed' } }
        'reserved'   { [void](Set-WindowsReservedStorageState -State Enabled) }
        'power'      { Set-PowerPlan $Rec.Old }
        'pua'        { Set-PuaState $Rec.Old }
        'dxpref'     { Set-DxPref $Rec.Target $Rec.Old }
        'bgsvc'      { Set-ServiceStart $Rec.Target $Rec.Old }
        'netprot'    { Set-NetProtection $Rec.Old }
        'addfeature' { [void](Disable-WindowsOptionalFeature -Online -FeatureName $Rec.Target -NoRestart -WarningAction SilentlyContinue) }
        'dropkey'    { [void](New-Item -Path $Rec.Target -Force -Value "$($Rec.Old)") }
        'capslock'   { Set-CapsLock $true }
        'ctxmenu'    { Set-MenuOn $Rec.Target $true }
        'app'        { return "Use Add back for: $($Rec.Target)" }
    }
}
function Invoke-Strip($Items, [scriptblock]$Report) {
    New-DataDir; Sync-Choices
    $undo = Join-Path $script:DataDir ("undo-{0:yyyyMMdd-HHmmss-fff}.jsonl" -f (Get-Date))
    $ok = 0; $bad = @()
    foreach ($i in $Items) {
        & $Report $i.Name
        foreach ($t in @(Get-Pending $i)) {
            try { Invoke-Target $i $t $undo; $ok++ } catch { $bad += "$($i.Name) - $($t): $($_.Exception.Message)" }
        }
    }
    # Look again: Windows sometimes reports success and keeps the old state.
    & $Report 'checking the result'
    if ($Items | Where-Object Kind -eq 'app') { $script:Apps = @(Get-InstalledAppNames) }
    foreach ($i in $Items | Where-Object Kind -in 'power', 'app', 'svc', 'task', 'reg', 'hibernate', 'pua', 'dxpref', 'bgsvc', 'netprot', 'dropkey', 'capslock', 'ctxmenu') {
        foreach ($t in @(Get-Pending $i)) { if (-not ($bad -like "$($i.Name) - $($t):*")) { $bad += "$($i.Name) - $($t): Windows kept it" } }
    }
    Save-Choices (@($script:Choices) + @($Items | Where-Object { $_.Kind -ne 'cleanup' -and -not @($bad -like "$($_.Name) - *").Count } | ForEach-Object Id))
    [pscustomobject]@{ Changed = $ok; Failed = $bad }
}
# ---- My choices: what the user removed or changed with this app, so it can be done again after a big Windows update
# One id per line. Only ids from this app's own list ever count.
function Read-Choices {
    $f = Join-Path $script:DataDir 'choices.txt'; $known = @($script:Catalog.Id)
    $script:Choices = @(if (Test-Path -LiteralPath $f) { Get-Content -LiteralPath $f -Encoding UTF8 | Where-Object { $_ -in $known } | Select-Object -Unique })
}
function Save-Choices($Ids) { New-DataDir; $script:Choices = @($Ids | Where-Object { $_ } | Select-Object -Unique); [IO.File]::WriteAllLines((Join-Path $script:DataDir 'choices.txt'), [string[]]$script:Choices) }
# Older versions kept no list. Start it with everything in the undo files that is still in place.
function Sync-Choices {
    if (Test-Path -LiteralPath (Join-Path $script:DataDir 'choices.txt')) { Read-Choices; return }
    $script:Choices = @(); $ids = @()
    foreach ($f in @(Get-ChildItem $script:DataDir -Filter 'undo-*.jsonl' -ErrorAction SilentlyContinue)) {
        foreach ($line in @(Get-Content -LiteralPath $f.FullName -Encoding UTF8 | Where-Object { $_.Trim() })) { try { $ids += ($line | ConvertFrom-Json).Id } catch { } }
    }
    if ($ids) { $ids = @($ids | Select-Object -Unique); Save-Choices @($script:Catalog | Where-Object { $_.Id -in $ids -and -not @(Get-Pending $_).Count } | ForEach-Object Id) }
}
function Get-CameBack { @($script:Catalog | Where-Object { $_.Id -in $script:Choices -and @(Get-Pending $_).Count }) }
function Export-Choices($File) {
    [pscustomobject]@{ App = 'WinUltimate'; Version = $script:Version; Choices = @($script:Choices) } | ConvertTo-Json | Out-File -LiteralPath $File -Encoding UTF8
}
# A file from somebody else can only point at options this app has. Options that lower security are left out.
function Import-Choices($File) {
    if ((Get-Item -LiteralPath $File).Length -gt 1MB) { throw 'This is not a choices file from WinUltimate.' }
    $j = try { Get-Content -LiteralPath $File -Raw -Encoding UTF8 | ConvertFrom-Json } catch { }
    if ("$($j.App)" -ne 'WinUltimate' -or $null -eq $j.Choices) { throw 'This is not a choices file from WinUltimate.' }
    $ids = @($j.Choices | Where-Object { $_ -is [string] } | Select-Object -Unique)
    $found = @($script:Catalog | Where-Object { $_.Id -in $ids })
    $use = @($found | Where-Object Level -ne 'Weakens security')
    [pscustomobject]@{ Ids = @($use | ForEach-Object Id); Unknown = $ids.Count - $found.Count; Weak = $found.Count - $use.Count }
}

function Invoke-Undo([scriptblock]$Report) {
    $ok = 0; $bad = @(); $manual = @()
    # Newest first, so the oldest saved value is the one left in place.
    foreach ($f in @(Get-ChildItem $script:DataDir -Filter 'undo-*.jsonl' -ErrorAction SilentlyContinue | Sort-Object Name -Descending)) {
        $recs = @(Get-Content -LiteralPath $f.FullName -Encoding UTF8 | Where-Object { $_.Trim() }); [array]::Reverse($recs)
        $before = $bad.Count
        foreach ($line in $recs) {
            try { $r = $line | ConvertFrom-Json; & $Report $r.Target; $m = Undo-Record $r; if ($m) { $manual += $m } else { $ok++ } }
            catch { $bad += $_.Exception.Message }
        }
        if ($bad.Count -eq $before) { Rename-Item -LiteralPath $f.FullName -NewName ($f.Name + '.done') }
    }
    Sync-Choices; Save-Choices @($script:Catalog | Where-Object { $_.Id -in $script:Choices -and $bad.Count -and -not @(Get-Pending $_).Count } | ForEach-Object Id)
    [pscustomobject]@{ Restored = $ok; Failed = $bad; Manual = @($manual | Select-Object -Unique) }
}
function New-RestorePoint {
    try {
        $last = (@(Get-ComputerRestorePoint) | Measure-Object SequenceNumber -Maximum).Maximum
        $rk = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore'; $rn = 'SystemRestorePointCreationFrequency'
        $limit = Get-RegValue $rk $rn; Set-RegValue $rk $rn 0
        try { Checkpoint-Computer -Description 'Before WinUltimate' -RestorePointType MODIFY_SETTINGS -WarningAction SilentlyContinue } finally { Set-RegValue $rk $rn $limit }
        (@(Get-ComputerRestorePoint) | Measure-Object SequenceNumber -Maximum).Maximum -gt $last
    } catch { $false }
}

# ---- Add back: works on anything that is off or missing now, whoever turned it off
# Windows' own values. Settings not listed here do not exist on a fresh Windows, so they are deleted.
$script:Defaults = @{
    'StickyKeys|Flags' = '510'; 'Keyboard Response|Flags' = '126'; 'ToggleKeys|Flags' = '62'; 'generativeAI|Value' = 'Allow'
    MenuShowDelay = '400'; MouseSpeed = '1'; MouseThreshold1 = '6'; MouseThreshold2 = '10'; MinAnimate = '1'; InitialKeyboardIndicators = '2147483648'
    EnableTransparency = 1; TaskbarAnimations = 1; HideFileExt = 1; AppsUseLightTheme = 1; SystemUsesLightTheme = 1; ShowTaskViewButton = 1
    SystemResponsiveness = 20; SvcHostSplitThresholdInKB = 3670016; DisabledComponents = 0; DisplayParameters = 0; LongPathsEnabled = 0
    GlobalUserDisabled = 0; DisableCoInstallers = 0; ToastEnabled = 1; GameDVR_Enabled = 1; AppCaptureEnabled = 1; DisableAutoplay = 0
    RestrictAnonymous = 0; RestrictAnonymousSAM = 1; RestrictNullSessAccess = 1; fAllowToGetHelp = 1; fAllowFullControl = 1
    EnableVirtualizationBasedSecurity = 1; Enabled = 1; Start = 1; ShowRecent = 1; ShowFrequent = 1; UseNexusForGameBarEnabled = 1
    AmbientLightingEnabled = 1; RestrictImplicitInkCollection = 0; RestrictImplicitTextCollection = 0; HarvestContacts = 1
    TailoredExperiencesWithDiagnosticDataEnabled = 1; 'System.IsPinnedToNameSpaceTree' = 1
    DynamicScrollbars = 1; RightCompanionToggledOpen = 1; RotatingLockScreenOverlayEnabled = 1; EnableSnapAssistFlyout = 1; PowerThrottlingOff = 0; SearchboxTaskbarMode = 2; VerboseStatus = 0
    Hidden = 2; AutoCheckSelect = 0; MMTaskbarMode = 0; WindowArrangementActive = '1'; RestartApps = 0; LegacyDefaultPrinterMode = 0; FullPath = 0; SeparateProcess = 0
    ColorPrevalence = 0; EnableFirstLogonAnimation = 1; CrashDumpEnabled = 7
}
# RemoteRegistry is missing on purpose: Windows itself ships it disabled.
$script:ServiceDefaults = @{
    DiagTrack = 'auto'; dmwappushservice = 'demand'; RetailDemo = 'demand'; Fax = 'demand'; MapsBroker = 'delayed-auto'; WMPNetworkSvc = 'demand'
    HpTouchpointAnalyticsService = 'auto'; WSAIFabricSvc = 'demand'; CscService = 'demand'; lfsvc = 'demand'; SCardSvr = 'demand'; ScDeviceEnum = 'demand'
    SCPolicySvc = 'demand'; SEMgrSvc = 'demand'; WalletService = 'demand'; PhoneSvc = 'demand'; FDResPub = 'demand'; fdPHost = 'demand'; TrkWks = 'auto'
    WSearch = 'delayed-auto'; Spooler = 'auto'; stisvc = 'demand'; LanmanServer = 'auto'; icssvc = 'demand'; WbioSrvc = 'demand'
    DDVDataCollector = 'auto'; DDVRulesProcessor = 'auto'; DDVCollectorSvcApi = 'demand'; ASUSSystemAnalysis = 'auto'; ASUSSystemDiagnosis = 'auto'
    HPAppHelperCap = 'auto'; HPDiagsCap = 'auto'; HPNetworkCap = 'auto'; HPOmenCap = 'auto'; HPSysInfoCap = 'auto'
    SysMain = 'auto'; WerSvc = 'demand'; bthserv = 'demand'; PcaSvc = 'delayed-auto'; LanmanWorkstation = 'auto'; DPS = 'auto'
    XblAuthManager = 'demand'; XblGameSave = 'demand'; XboxNetApiSvc = 'demand'; XboxGipSvc = 'demand'
}
# Old features with known security holes only come back through Undo everything.
$script:NeverAdd = 'SMB1Protocol', 'MicrosoftWindowsPowerShellV2Root'
$script:BackCatalog = New-Object System.Collections.ArrayList
function Add-Back($Group, $Kind, $Name, $Targets, $Note) {
    [void]$script:BackCatalog.Add([pscustomobject]@{ Id = "$Kind/$Name"; Level = $Group; Kind = $Kind; Name = $Name; Targets = @($Targets); Note = $Note; Requires = @() })
}
function Initialize-BackCatalog {
    # package name|store id (msstore) or winget id. An empty id means only a copy still on this PC can be used.
    $g = 'Apps'
    foreach ($a in @(
        'Calculator|Microsoft.WindowsCalculator|9WZDNCRFHVN5', 'Camera|Microsoft.WindowsCamera|9WZDNCRFJBBG', 'Clipchamp|Clipchamp.Clipchamp|9P1J8S7CCWWT',
        'Clock|Microsoft.WindowsAlarms|9WZDNCRFJ3PR', 'Copilot|Microsoft.Copilot|9NHT9RB2F4HD', 'Dev Home (now Windows Advanced Settings)|Microsoft.Windows.DevHome|9N8MHTPHNGVV',
        'Feedback Hub|Microsoft.WindowsFeedbackHub|9NBLGGH4R32N', 'Get Help|Microsoft.GetHelp|9PKDZBMV1H3T', 'Media Player|Microsoft.ZuneMusic|9WZDNCRFJ3PT',
        'Microsoft 365|Microsoft.MicrosoftOfficeHub|9WZDNCRD29V9', 'Movies and TV|Microsoft.ZuneVideo|9WZDNCRFJ3P2', 'News|Microsoft.BingNews|9WZDNCRFHVFW',
        'Notepad|Microsoft.WindowsNotepad|9MSMLRH6LZF3', 'Outlook|Microsoft.OutlookForWindows|9NRX63209R7B', 'Paint|Microsoft.Paint|9PCFS5B6T72H',
        'Phone Link|Microsoft.YourPhone|9NMPJ99VJBWV', 'Phone Link background part|MicrosoftWindows.CrossDevice|9NTXGKQ8P7N0', 'Photos|Microsoft.Windows.Photos|9WZDNCRFJBH4',
        'Power Automate|Microsoft.PowerAutomateDesktop|9NFTCH6J7FHV', 'Quick Assist|MicrosoftCorporationII.QuickAssist|9P7BP5VNWKX5', 'Snipping Tool|Microsoft.ScreenSketch|9MZ95KL8MR0L',
        'Sound Recorder|Microsoft.WindowsSoundRecorder|9WZDNCRFHWKN', 'Sticky Notes|Microsoft.MicrosoftStickyNotes|9NBLGGH4QGHW', 'Teams|MSTeams|XP8BT8DW290MPQ',
        'Terminal|Microsoft.WindowsTerminal|Microsoft.WindowsTerminal', 'To Do|Microsoft.Todos|9NBLGGH5R558', 'Weather|Microsoft.BingWeather|9WZDNCRFJ3Q2', 'WhatsApp|5319275A.WhatsAppDesktop|9NKSQGP7F2NH', 'OMEN Gaming Hub|AD2F1837.OMENCommandCenter|9NQDW009T0T5',
        'HP Smart (printer app)|AD2F1837.HPPrinterControl|9WZDNCRFHWLH', 'Prime Video|AmazonVideo.PrimeVideo|9P6RC76MSMMJ',
        'Web search in Start|Microsoft.BingSearch|9NZBF4GT040C', 'Widgets|MicrosoftWindows.Client.WebExperience|9MSSGKG348SP', 'Widgets news feed|Microsoft.StartExperiencesApp|9PC1H9VN18CM',
        'Xbox app|Microsoft.GamingApp|9MV0B5HZVK9Z', 'Xbox Game Bar|Microsoft.XboxGamingOverlay|9NZKPSTSNW4P', 'Xbox sign-in|Microsoft.XboxIdentityProvider|9WZDNCRD1HKW')) {
        $n, $pkg, $id = $a -split '\|'
        $note = switch ($n) { 'Copilot' { 'Also add back Windows AI, Copilot, Recall and Widgets below' } 'Widgets' { 'Also add back Windows AI, Copilot, Recall and Widgets below' }
            'Teams' { 'Also add back Removed apps coming back below' } 'Outlook' { 'Also add back Removed apps coming back below' } 'Web search in Start' { 'Also add back Web results in Start search below' } default { 'Installs it again' } }
        # Only offered on PCs of that maker, or if this app removed it.
        if ($pkg -like 'AD2F1837.*' -and (Get-RegValue 'HKLM:\HARDWARE\DESCRIPTION\System\BIOS' 'SystemManufacturer') -notmatch '^(HP|Hewlett)') { continue }
        Add-Back $g addapp $n "$pkg|$id" $note
    }
    Add-Back $g addprogram 'Microsoft Edge' "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe|Microsoft.Edge" 'Installs it again'
    Add-Back $g addprogram 'OneDrive' "$env:LOCALAPPDATA\Microsoft\OneDrive\OneDrive.exe;$env:ProgramFiles\Microsoft OneDrive\OneDrive.exe|Microsoft.OneDrive" 'Installs it again'
    Add-Back $g store 'Microsoft Store' 'store' 'Needed for most apps above; takes a few minutes in the background'

    $g = 'Windows features'
    Add-Back $g feature '.NET Framework 3.5' 'NetFx3' 'Needed by some older games and programs'
    Add-Back $g feature 'DirectPlay' 'DirectPlay' 'Needed by some very old games'
    Add-Back $g feature 'Print to PDF' 'Printing-PrintToPDFServices-Features' 'Saves any page as a PDF; Printing and scanning must be on'
    Add-Back $g feature 'Windows Media Player (classic)' 'WindowsMediaPlayer' 'Some older games play video with it'
    Add-Back $g feature 'Windows Sandbox' 'Containers-DisposableClientVM' 'Try programs safely; can lower FPS and upset some anti-cheats'
    Add-Back $g feature 'Hyper-V' 'Microsoft-Hyper-V-All' 'Virtual machines; can lower FPS and upset some anti-cheats'
    Add-Back $g feature 'Linux on Windows (WSL)' 'Microsoft-Windows-Subsystem-Linux', 'VirtualMachinePlatform' 'For developers; can lower FPS'

    $g = 'Turned off by another tool'
    Add-Back $g svc 'Faster app loading (SysMain)' 'SysMain' 'Also runs memory compression'
    Add-Back $g memory 'Memory compression' 'memory compression' 'Helps when RAM runs low'
    Add-Back $g svc 'Bluetooth' 'bthserv' 'Needed for Bluetooth headsets and controllers'
    Add-Back $g svc 'Xbox services' 'XblAuthManager', 'XblGameSave', 'XboxNetApiSvc', 'XboxGipSvc' 'Sign-in, cloud saves and controllers'
    Add-Back $g svc 'Crash report service' 'WerSvc' 'Windows default'
    Add-Back $g svc 'Help for old programs' 'PcaSvc' 'Suggests fixes for old games'
    Add-Back $g svc 'Opening files on other PCs' 'LanmanWorkstation' 'Network drives and shared folders'
    Add-Back $g svc 'Windows troubleshooting' 'DPS' 'Finds and explains problems'
}
# What this app saved before its first change to a target, if it did.
function Read-SavedValues {
    $script:Saved = @{}
    foreach ($f in @(Get-ChildItem $script:DataDir -Filter 'undo-*.jsonl' -ErrorAction SilentlyContinue | Sort-Object Name)) {
        foreach ($line in @(Get-Content -LiteralPath $f.FullName -Encoding UTF8 | Where-Object { $_.Trim() })) {
            try { $r = $line | ConvertFrom-Json; if (-not $script:Saved.ContainsKey($r.Target)) { $script:Saved[$r.Target] = $r.Old } } catch { }
        }
    }
}
function Get-BackValue($Kind, $Target) {
    if ($script:Saved -and $script:Saved.ContainsKey($Target)) {
        $old = $script:Saved[$Target]
        # The undo file is only trusted for values of the right shape.
        if ($Kind -eq 'svc' -and $old -in 'auto', 'delayed-auto', 'demand') { return $old }
        if ($Kind -eq 'reg' -and ($null -eq $old -or $old -is [int] -or $old -is [string])) { return $old }
    }
    if ($Kind -eq 'svc') { return $script:ServiceDefaults[$Target] }
    $p, $n, $v = Split-Setting $Target
    $full = "$(Split-Path $p -Leaf)|$n"
    if ($script:Defaults.ContainsKey($full)) { $script:Defaults[$full] } elseif ($script:Defaults.ContainsKey($n)) { $script:Defaults[$n] }
}
# The parts of an item that are off or missing now and can come back.
function Get-Missing($Item) {
    if ($Item.Requires.Count -and -not ($Item.Requires | Where-Object { Test-Path $_ })) { return }
    foreach ($t in $Item.Targets) {
        $can = switch ($Item.Kind) {
            'svc'        { (Get-ServiceStart $t) -eq 'disabled' -and [bool](Get-BackValue svc $t) }
            'task'       { (Get-TaskEnabled $t) -eq $false }
            'feature'    { $t -notin $script:NeverAdd -and $script:FeaturesOff -contains $t }
            'capability' { @($script:CapabilitiesOff | Where-Object { $_ -like "$t~*" }).Count -gt 0 }
            'hibernate'  { (Get-RegValue 'HKLM:\SYSTEM\CurrentControlSet\Control\Power' 'HibernateEnabled') -eq 0 }
            'reserved'   { $script:ReservedOff }
            'memory'     { $script:MemoryOff }
            # Turning this off is only offered when this app turned it on.
            'dxpref'     { -not $script:SkipUserSettings -and (Get-DxPref $t) -eq '1' -and $script:Saved.ContainsKey($t) -and "$($script:Saved[$t])" -ne '1' }
            'bgsvc'      { (Get-ServiceStart $t) -eq 'demand' -and $script:Saved.ContainsKey($t) -and $script:Saved[$t] -in 'auto', 'delayed-auto' }
            'netprot'    { $script:NetProt -eq 1 -and $script:Saved.ContainsKey($t) -and $script:Saved[$t] -in 0, 2 }
            'addfeature' { $script:Features -contains $t -and $script:Saved.ContainsKey($t) }
            'dropkey'    { -not (Test-Path -LiteralPath $t) -and (Test-Path -LiteralPath (Split-Path $t)) }
            'capslock'   { (Get-KeyMap) -eq $script:NoCaps }
            'ctxmenu'    { -not (Get-MenuOn $t) -and ($t -like 'clsid:*' -or (Test-RegKey $t.Substring(5))) }
            'startask'   { (Get-TaskEnabled $t) -eq $false }
            'pua'        { $script:Pua -eq 1 -and $script:Saved.ContainsKey($t) -and $script:Saved[$t] -in 0, 2 }
            'power'      { (Get-PowerPlan) -eq $script:FastPlan }
            'store'      { $script:Apps -notcontains 'Microsoft.WindowsStore' }
            'startup'    { @(Get-StartupEntries | Where-Object { $_.Id -eq $t -and -not $_.On }).Count -gt 0 }
            'addapp'     { -not $script:SkipUserSettings -and $script:Apps -notcontains ($t -split '\|')[0] }
            'addprogram' { -not $script:SkipUserSettings -and -not (($t -split '\|')[0] -split ';' | Where-Object { Test-Path -LiteralPath $_ }) }
            'reg'        {
                $p, $n, $v = Split-Setting $t
                if (($script:SkipUserSettings -and $p -like 'HKCU:*') -or ($Item.Level -eq 'Stronger security' -and -not $script:Saved.ContainsKey($t))) { $false }
                else { try { $now = Get-RegValue $p $n; $back = Get-BackValue reg $t; $null -ne $now -and "$now" -eq "$v" -and ($null -eq $back -or "$back" -ne "$v") } catch { $false } }
            }
        }
        if ($can) { $t }
    }
}
function Get-BackItems {
    foreach ($e in @(Get-StartupEntries | Where-Object { -not $_.On })) { [pscustomobject]@{ Id = "startup/$($e.Id)"; Level = 'Startup off'; Kind = 'startup'; Name = "Start $($e.Name) with Windows"; Targets = @($e.Id); Note = 'Turned off now'; Requires = @() } }
    foreach ($t in @(Get-StoppedTasks)) { [pscustomobject]@{ Id = "startask/$($t.Path)"; Level = 'Startup off'; Kind = 'startask'; Name = "Run $($t.Name) by itself"; Targets = @($t.Path); Note = 'Turned off now'; Requires = @() } }
    @($script:BackCatalog) + @($script:Catalog | Where-Object Kind -ne 'app')
}
function Install-App($Package, $Id) {
    # A copy Windows still has on disk is quickest and needs no internet.
    if ($Package) {
        $local = Get-AppxPackage -AllUsers -Name $Package | Where-Object { $_.Name -eq $Package -and $_.InstallLocation } | Sort-Object { [version]$_.Version } -Descending |
            ForEach-Object { Join-Path $_.InstallLocation 'AppxManifest.xml' } | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
        if ($local) { try { Add-AppxPackage -Register $local -DisableDevelopmentMode; return } catch { } }
    }
    if (-not $Id) { throw 'No copy left on this PC and it is not in the Store' }
    $winget = Get-Command winget.exe -ErrorAction SilentlyContinue
    if (-not $winget) { throw 'App Installer (winget) is missing. Add back Microsoft Store, then get App Installer from it.' }
    $source = if ($Id -match '\.') { 'winget' } else { 'msstore' }
    $out = & $winget.Source install --exact --id $Id --source $source --silent --disable-interactivity --accept-package-agreements --accept-source-agreements
    # -1978335189 means it is already installed and up to date.
    if ($LASTEXITCODE -notin 0, -1978335189) { throw "The install failed ($LASTEXITCODE): $(@($out | Where-Object { $_ -match '[a-z]{3}' })[-1])" }
}
function Restore-Target($Item, $Target) {
    switch ($Item.Kind) {
        'svc'        { Set-ServiceStart $Target (Get-BackValue svc $Target) }
        'task'       { Set-TaskEnabled $Target $true }
        'reg'        { $p, $n, $v = Split-Setting $Target; Set-RegValue $p $n (Get-BackValue reg $Target); if ($n -eq '') { Remove-EmptyKey $p } }
        'feature'    { [void](Enable-WindowsOptionalFeature -Online -FeatureName $Target -All -NoRestart -WarningAction SilentlyContinue) }
        'capability' { Get-WindowsCapability -Online -Name "$Target~*" | Where-Object State -ne 'Installed' | ForEach-Object { [void](Add-WindowsCapability -Online -Name $_.Name) } }
        'hibernate'  { & powercfg.exe /hibernate on; if ($LASTEXITCODE) { throw 'powercfg failed' } }
        'reserved'   { [void](Set-WindowsReservedStorageState -State Enabled) }
        'pua'        { Set-PuaState $script:Saved[$Target] }
        'dxpref'     { Set-DxPref $Target $script:Saved[$Target] }
        'bgsvc'      { Set-ServiceStart $Target $script:Saved[$Target] }
        'netprot'    { Set-NetProtection $script:Saved[$Target] }
        'addfeature' { [void](Disable-WindowsOptionalFeature -Online -FeatureName $Target -NoRestart -WarningAction SilentlyContinue) }
        'dropkey'    { [void](New-Item -Path $Target -Force -Value $(if ($script:Saved[$Target]) { "$($script:Saved[$Target])" } else { 'Removable Drives' })) }
        'capslock'   { Set-CapsLock $true }
        'ctxmenu'    { Set-MenuOn $Target $true }
        'startask'   { Set-StartupTask $Target $true }
        'memory'     { Enable-MMAgent -MemoryCompression }
        'power'      { Set-PowerPlan $(if ($script:Saved["$Target"]) { $script:Saved["$Target"] } else { '381b4222-f694-41f0-9685-ff5bb260df2e' }) }
        'store'      { Start-Process wsreset.exe -ArgumentList '-i' -WindowStyle Hidden }
        'startup'    { Set-StartupEntry $Target $true }
        'addapp'     { $pkg, $id = $Target -split '\|'; Install-App $pkg $id }
        'addprogram' { Install-App '' ($Target -split '\|')[1] }
    }
}
function Invoke-AddBack($Items, [scriptblock]$Report) {
    Read-SavedValues; Sync-Choices
    $ok = 0; $bad = @(); $back = @()
    foreach ($i in $Items) {
        & $Report $i.Name
        foreach ($t in @(Get-Missing $i)) { try { Restore-Target $i $t; $ok++; $back += $(if ($i.Kind -eq 'addapp') { ($t -split '\|')[0] } else { $t }) } catch { $bad += "$($i.Name): $($_.Exception.Message)" } }
    }
    # What the user wants back is no longer a choice to repeat.
    if ($back) { $gone = @($script:Catalog | Where-Object { @($_.Targets | Where-Object { $_ -in $back }).Count } | ForEach-Object Id); Save-Choices @($script:Choices | Where-Object { $_ -notin $gone }) }
    & $Report 'checking the result'
    if ($Items | Where-Object Kind -eq 'addapp') { $script:Apps = @(Get-InstalledAppNames) }
    foreach ($i in $Items | Where-Object Kind -in 'svc', 'task', 'reg', 'hibernate', 'power', 'startup', 'addapp', 'addprogram', 'dxpref', 'bgsvc', 'netprot', 'dropkey', 'capslock', 'ctxmenu', 'startask') {
        if (-not ($bad -like "$($i.Name):*") -and @(Get-Missing $i).Count) { $bad += "$($i.Name): Windows kept it off or it is still installing" }
    }
    [pscustomobject]@{ Changed = $ok; Failed = $bad }
}

# ---- Shared small parts of the window and engine
# Lets the window redraw during long work.
$script:StepClock = [Diagnostics.Stopwatch]::StartNew()
function Step-Window([switch]$Now) {
    if (-not $script:Form -or (-not $Now -and $script:StepClock.ElapsedMilliseconds -lt 50)) { return }
    $script:Form.Dispatcher.Invoke([action] { }, [Windows.Threading.DispatcherPriority]::Background); $script:StepClock.Restart()
}
function New-DataDir { if (-not (Test-Path -LiteralPath $script:DataDir)) { [void](New-Item -ItemType Directory $script:DataDir) }; if (Test-Admin) { Protect-DataDir } }
# This app runs as admin and reads its own files, so other programs may read this folder but not write in it.
function Protect-DataDir {
    if ($script:DirSafe -eq $script:DataDir -or -not (Test-Path -LiteralPath $script:DataDir)) { return }
    if ((Get-Item -LiteralPath $script:DataDir -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "$($script:DataDir) is a link to another place. Delete the link and try again." }
    $acl = New-Object Security.AccessControl.DirectorySecurity; $acl.SetAccessRuleProtection($true, $false)
    foreach ($x in @('S-1-5-18', 'FullControl'), @('S-1-5-32-544', 'FullControl'), @('S-1-5-32-545', 'ReadAndExecute')) {
        $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule (New-Object Security.Principal.SecurityIdentifier $x[0]), $x[1], 'ContainerInherit, ObjectInherit', 'None', 'Allow'))
    }
    $acl.SetOwner((New-Object Security.Principal.SecurityIdentifier 'S-1-5-32-544'))
    Set-Acl -LiteralPath $script:DataDir -AclObject $acl
    if (@(Get-ChildItem -LiteralPath $script:DataDir -Force).Count) { [void](& icacls.exe "$($script:DataDir)\*" /setowner '*S-1-5-32-544' /T /C /Q); [void](& icacls.exe "$($script:DataDir)\*" /reset /T /C /Q) }
    $script:DirSafe = $script:DataDir
}
function Add-Native {
    if ('WinUlt.Row' -as [type]) { return }
    Add-Type -TypeDefinition @'
using System; using System.Collections.Generic; using System.ComponentModel; using System.Runtime.InteropServices; using System.Threading; using System.Threading.Tasks; using Microsoft.Win32;
namespace WinUlt {
  public class Section { public string Title { get; set; } public string Text { get; set; } public string Key { get; set; } }
  public class Row : INotifyPropertyChanged {
    public event PropertyChangedEventHandler PropertyChanged;
    bool on;
    public string Name { get; set; } public string Note { get; set; } public string Right { get; set; } public string Icon { get; set; }
    public string Topics { get; set; } public Section Section { get; set; } public object Item { get; set; } public bool Warn { get; set; } public bool IsTool { get; set; } public long Size { get; set; } public double Share { get; set; } public bool HasShare { get; set; }
    public bool On { get { return on; } set { if (on == value) return; on = value; if (PropertyChanged != null) PropertyChanged(this, new PropertyChangedEventArgs("On")); } }
  }
  // Shows the app in another language. Looks up whole sentences; {0} in a sentence stands for a part that changes, which is looked up too.
  public static class Words {
    class Form { public System.Text.RegularExpressions.Regex Find; public string To; public string Start; public bool Colon; }
    static Dictionary<string, string> exact = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase), seen = new Dictionary<string, string>();
    static List<Form> forms = new List<Form>(); public static bool On; public static HashSet<string> Missed = new HashSet<string>();
    public static void Load(string[] from, string[] to) {
      exact.Clear(); forms.Clear(); seen.Clear(); Missed.Clear(); On = from.Length > 0;
      var keys = new List<string>();
      for (int i = 0; i < from.Length; i++) { if (from[i].Contains("{0}")) keys.Add(from[i]); exact[from[i]] = to[i]; }
      for (int i = 0; i < from.Length; i++) { // sentences on their own, for when they are shown next to others
        if (from[i].Contains("{0}")) continue; var a = Cut(from[i]); var b = Cut(to[i]); if (a.Length < 2 || a.Length != b.Length) continue;
        for (int n = 0; n < a.Length; n++) if (!exact.ContainsKey(a[n])) exact[a[n]] = b[n];
      }
      keys.Sort(delegate(string a, string b) { int c = Plain(b).CompareTo(Plain(a)); return c != 0 ? c : string.CompareOrdinal(a, b); });
      foreach (var k in keys) {
        string p = System.Text.RegularExpressions.Regex.Replace(System.Text.RegularExpressions.Regex.Escape(k), @"\\\{(\d)}", "(?<p$1>.*?)");
        forms.Add(new Form { Find = new System.Text.RegularExpressions.Regex("^" + p + "$", System.Text.RegularExpressions.RegexOptions.CultureInvariant), To = exact[k], Colon = k.Contains(": "), Start = k.Substring(0, k.IndexOf("{0}")) });
      }
    }
    static string[] Cut(string s) { return System.Text.RegularExpressions.Regex.Split(s, @"(?<=[.?!]) (?=[\p{Lu}¿¡])"); }
    static int Plain(string s) { return System.Text.RegularExpressions.Regex.Replace(s, @"\{\d}", "").Length; }
    public static string T(string s) {
      if (!On || string.IsNullOrEmpty(s)) return s;
      string r; if (seen.TryGetValue(s, out r)) return r;
      if (s.IndexOf('\n') >= 0) { var l = s.Split('\n'); for (int i = 0; i < l.Length; i++) l[i] = T(l[i]); r = string.Join("\n", l); } else r = Line(s, 0);
      if (seen.Count > 20000) seen.Clear(); seen[s] = r; seen[r] = r; return r;
    }
    static string Line(string s, int deep) {
      string t = s.Trim(); if (t.Length == 0) return s; bool ok = false; string r = Find(t, deep, ref ok);
      if (!ok) { // not known as a whole: sentence by sentence
        var l = Cut(t);
        if (l.Length > 1) { for (int i = 0; i < l.Length; i++) { bool one = false; l[i] = Find(l[i], deep, ref one); ok |= one; } r = string.Join(" ", l); }
        if (!ok && deep == 0) Missed.Add(t);
      }
      int at = s.IndexOf(t); return s.Substring(0, at) + r + s.Substring(at + t.Length);
    }
    static string Find(string t, int deep, ref bool ok) {
      string r; if (exact.TryGetValue(t, out r)) { ok = true; if (deep > 0 && char.IsLower(t[0]) && r.Length > 1 && char.IsUpper(r[0]) && char.IsLower(r[1])) r = char.ToLower(r[0]) + r.Substring(1); return t.Length > 2 && t == t.ToUpperInvariant() ? r.ToUpperInvariant() : r; }
      if (deep > 3) return t; int at = t.IndexOf(": "); bool named = at > 0 && exact.ContainsKey(t.Substring(0, at));
      foreach (var f in forms) {
        if (!t.StartsWith(f.Start, StringComparison.Ordinal)) continue;
        var m = f.Find.Match(t); if (m.Success && named && !f.Colon) { ok = true; return exact[t.Substring(0, at)] + ": " + Line(t.Substring(at + 2), deep + 1); } if (!m.Success) continue;
        ok = true; return System.Text.RegularExpressions.Regex.Replace(f.To, @"\{(\d)}", delegate(System.Text.RegularExpressions.Match x) { return Line(m.Groups["p" + x.Groups[1].Value].Value, deep + 1); });
      }
      return t;
    }
  }
  // Writes random data over a file where it is, so nothing of it stays behind on a hard disk. Refuses anything that is not a plain single file.
  public class Shred {
    [StructLayout(LayoutKind.Sequential, Pack = 4)] struct Info { public uint Attr; public long a, b, c; public uint Vol, SizeHigh, SizeLow, Links, IdHigh, IdLow; }
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool GetFileInformationByHandle(Microsoft.Win32.SafeHandles.SafeFileHandle h, out Info i);
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)] static extern uint GetFinalPathNameByHandle(Microsoft.Win32.SafeHandles.SafeFileHandle h, System.Text.StringBuilder s, uint n, uint flags);
    public volatile bool Done; public string Error; public long Bytes;
    public static Shred Start(string path) { var s = new Shred(); var t = new Thread(delegate() { try { s.Run(path); } catch (Exception e) { s.Error = e.Message; } s.Done = true; }); t.IsBackground = true; t.Start(); return s; }
    void Run(string path) {
      var at = System.IO.File.GetAttributes(path);
      if ((at & (System.IO.FileAttributes.ReparsePoint | System.IO.FileAttributes.Directory | System.IO.FileAttributes.Offline)) != 0) throw new Exception("It is a link, a folder or a file that is only online");
      if ((at & System.IO.FileAttributes.ReadOnly) != 0) throw new Exception("It is marked read-only");
      if ((at & (System.IO.FileAttributes.Compressed | System.IO.FileAttributes.SparseFile)) != 0) throw new Exception("It is compressed by Windows, so its old place on the drive cannot be reached");
      using (var f = new System.IO.FileStream(path, System.IO.FileMode.Open, System.IO.FileAccess.ReadWrite, System.IO.FileShare.None, 4096, System.IO.FileOptions.WriteThrough)) {
        Info i; if (!GetFileInformationByHandle(f.SafeFileHandle, out i)) throw new System.ComponentModel.Win32Exception();
        var real = new System.Text.StringBuilder(2048); uint len = GetFinalPathNameByHandle(f.SafeFileHandle, real, 2048, 0);
        if (len == 0 || len > 2047 || !string.Equals(real.ToString(), @"\\?\" + path, StringComparison.OrdinalIgnoreCase)) throw new Exception("It is reached through a link to another place");
        if (i.Links > 1) throw new Exception("The same file has a second name somewhere else, which would be destroyed too");
        var b = new byte[1 << 20]; long left = f.Length;
        using (var r = new System.Security.Cryptography.RNGCryptoServiceProvider()) while (left > 0) { r.GetBytes(b); int n = (int)Math.Min(left, b.Length); f.Write(b, 0, n); left -= n; Bytes += n; }
        f.Flush(true);
      }
      string dir = System.IO.Path.GetDirectoryName(path), to = System.IO.Path.Combine(dir, Guid.NewGuid().ToString("N")); System.IO.File.Move(path, to);
      using (var f = new System.IO.FileStream(to, System.IO.FileMode.Open, System.IO.FileAccess.Write)) f.SetLength(0);
      System.IO.File.Delete(to);
    }
  }
  // Every screen in use: size, refresh rate now, and the best rate at that size.
  public class Screen {
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] struct Device { public int Size; [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string Name; [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string Text; public int Flags; [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string Id; [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string Key; }
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] struct Mode { [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string Name; public short Spec, Driver, Size, Extra; public int Fields, X, Y, Turn, Fixed; public short Color, Duplex, YRes, TT, Collate; [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string Form; public short LogPixels; public int Bits, Width, Height, Flags, Hz, a, b, c, d, e, f, g, h; }
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern bool EnumDisplayDevicesW(string name, uint i, ref Device d, uint flags);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern bool EnumDisplaySettingsW(string name, int i, ref Mode m);
    public string Card; public int Width, Height, Hz, Best;
    public static List<Screen> All() {
      var list = new List<Screen>();
      for (uint i = 0; ; i++) {
        var d = new Device(); d.Size = Marshal.SizeOf(typeof(Device)); if (!EnumDisplayDevicesW(null, i, ref d, 0)) break;
        if ((d.Flags & 1) == 0) continue;
        var m = new Mode(); m.Size = (short)Marshal.SizeOf(typeof(Mode)); if (!EnumDisplaySettingsW(d.Name, -1, ref m)) continue;
        var s = new Screen { Card = d.Text, Width = m.Width, Height = m.Height, Hz = m.Hz, Best = m.Hz };
        for (int n = 0; ; n++) { var x = new Mode(); x.Size = m.Size; if (!EnumDisplaySettingsW(d.Name, n, ref x)) break; if (x.Width == s.Width && x.Height == s.Height && x.Hz > s.Best) s.Best = x.Hz; }
        list.Add(s);
      }
      return list;
    }
  }
  // Lists the files of one cleaning rule. Links are never followed, and a folder that cannot be read is skipped.
  public static class Junk {
    public static List<System.IO.FileInfo> Find(string root, string pattern, int days, bool flat) {
      var found = new List<System.IO.FileInfo>(); var limit = DateTime.Now.AddDays(-days); var todo = new Stack<System.IO.DirectoryInfo>(); todo.Push(new System.IO.DirectoryInfo(root));
      while (todo.Count > 0) {
        var d = todo.Pop(); System.IO.FileInfo[] files; System.IO.DirectoryInfo[] subs = null;
        try { files = d.GetFiles(pattern); if (!flat) subs = d.GetDirectories(); } catch (Exception) { continue; }
        foreach (var x in files) if ((x.Attributes & System.IO.FileAttributes.ReparsePoint) == 0 && (days == 0 || (x.LastWriteTime < limit && x.CreationTime < limit))) found.Add(x);
        if (subs != null) foreach (var s in subs) if ((s.Attributes & System.IO.FileAttributes.ReparsePoint) == 0) todo.Push(s);
      }
      return found;
    }
    public static long Size(System.IO.FileInfo[] files) { long n = 0; foreach (var f in files) n += f.Length; return n; }
    public static System.IO.FileInfo[] Biggest(System.IO.FileInfo[] files, int count) { var a = (System.IO.FileInfo[])files.Clone(); Array.Sort(a, (x, y) => y.Length.CompareTo(x.Length)); if (a.Length > count) Array.Resize(ref a, count); return a; }
  }
  // Closes File Explorer the way installers do, deletes its picture caches and starts it again.
  public class IconRepair {
    [StructLayout(LayoutKind.Sequential)] struct Proc { public int Id; public System.Runtime.InteropServices.ComTypes.FILETIME Start; }
    [DllImport("rstrtmgr.dll", CharSet = CharSet.Unicode)] static extern int RmStartSession(out uint h, int flags, System.Text.StringBuilder key);
    [DllImport("rstrtmgr.dll", CharSet = CharSet.Unicode)] static extern int RmRegisterResources(uint h, uint files, string[] f, uint procs, Proc[] p, uint services, string[] s);
    [DllImport("rstrtmgr.dll")] static extern int RmShutdown(uint h, uint flags, IntPtr cb);
    [DllImport("rstrtmgr.dll")] static extern int RmRestart(uint h, int flags, IntPtr cb);
    [DllImport("rstrtmgr.dll")] static extern int RmEndSession(uint h);
    public volatile bool Done; public string Error; public int Deleted, Kept;
    public static IconRepair Start(int[] ids, string[] files) {
      var j = new IconRepair(); var t = new Thread(() => { try { j.Run(ids, files); } catch (Exception e) { j.Error = e.Message; } j.Done = true; }); t.IsBackground = true; t.Start(); return j;
    }
    void Run(int[] ids, string[] files) {
      var list = new List<Proc>();
      foreach (var id in ids) try { using (var p = System.Diagnostics.Process.GetProcessById(id)) { long v = p.StartTime.ToFileTime(); var x = new Proc { Id = id }; x.Start.dwLowDateTime = (int)(v & 0xFFFFFFFF); x.Start.dwHighDateTime = (int)(v >> 32); list.Add(x); } } catch (ArgumentException) { }
      uint h; int e = RmStartSession(out h, 0, new System.Text.StringBuilder(64)); if (e != 0) throw new Win32Exception(e);
      try {
        if (list.Count > 0) { e = RmRegisterResources(h, 0, null, (uint)list.Count, list.ToArray(), 0, null); if (e != 0) throw new Win32Exception(e); e = RmShutdown(h, 1, IntPtr.Zero); }
        try {
          if (e != 0) throw new Win32Exception(e);
          foreach (var f in files) { bool ok = false; for (int i = 0; i < 8 && !ok; i++) { try { System.IO.File.Delete(f); ok = true; } catch { Thread.Sleep(100); } } if (ok) Deleted++; else Kept++; }
        } finally { if (list.Count > 0) RmRestart(h, 0, IntPtr.Zero); }
      } finally { RmEndSession(h); }
    }
  }
  // Measures every folder on a drive. Links are not followed and files that only exist in the cloud count as nothing.
  public class SpaceNode {
    public string Name; public long Size; public long Files; public bool IsFile; public SpaceNode Up; public List<SpaceNode> Kids = new List<SpaceNode>();
    public string Path { get { return Up == null ? Name : System.IO.Path.Combine(Up.Path, Name); } }
  }
  public class SpaceScan {
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode, Pack = 4)] struct Found {
      public uint Attributes; public long Made, Used, Changed; public uint SizeHigh, SizeLow, R0, R1;
      [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 260)] public string Name; [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 14)] public string Short;
    }
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern IntPtr FindFirstFileExW(string path, int level, out Found data, int op, IntPtr filter, int flags);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool FindNextFileW(IntPtr h, out Found data);
    [DllImport("kernel32.dll")] static extern bool FindClose(IntPtr h);
    public volatile bool Done, Stop; public string Error; public SpaceNode Root; public long Files, Bytes, Refused;
    const long Big = 10L << 20;
    public static SpaceScan Start(string path) {
      var j = new SpaceScan(); j.Root = new SpaceNode { Name = path };
      var t = new Thread(() => { try { j.Walk(j.Root, path, 0); } catch (Exception e) { j.Error = e.GetBaseException().Message; } j.Done = true; }, 16 << 20);
      t.IsBackground = true; t.Priority = ThreadPriority.BelowNormal; t.Start(); return j;
    }
    void Walk(SpaceNode n, string path, int depth) {
      if (Stop || depth > 400) return;
      Found f; long own = 0, ownFiles = 0; var subs = new List<SpaceNode>();
      var h = FindFirstFileExW(@"\\?\" + path.TrimEnd('\\') + @"\*", 1, out f, 0, IntPtr.Zero, 2);
      if (h == new IntPtr(-1)) { Interlocked.Increment(ref Refused); return; }
      try {
        do {
          if (f.Name == "." || f.Name == "..") continue;
          if ((f.Attributes & 0x10) != 0) { if ((f.Attributes & 0x400) == 0 || (f.R0 & 0x20000000) == 0) subs.Add(new SpaceNode { Name = f.Name, Up = n }); continue; }
          long size = (f.Attributes & 0x441000) != 0 ? 0 : ((long)f.SizeHigh << 32) | f.SizeLow;
          own += size; ownFiles++;
          if (size >= Big) n.Kids.Add(new SpaceNode { Name = f.Name, Up = n, Size = size, Files = 1, IsFile = true });
        } while (!Stop && FindNextFileW(h, out f));
      } finally { FindClose(h); }
      Interlocked.Add(ref Files, ownFiles); Interlocked.Add(ref Bytes, own);
      if (depth < 3) Parallel.ForEach(subs, new ParallelOptions { MaxDegreeOfParallelism = 4 }, d => Walk(d, path.TrimEnd('\\') + "\\" + d.Name, depth + 1));
      else foreach (var d in subs) Walk(d, path + "\\" + d.Name, depth + 1);
      foreach (var d in subs) { own += d.Size; ownFiles += d.Files; n.Kids.Add(d); }
      n.Kids.Sort((a, b) => b.Size.CompareTo(a.Size)); n.Size = own; n.Files = ownFiles;
    }
  }
  public static class Native {
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c);
    [DllImport("srclient.dll")] public static extern int SRRemoveRestorePoint(int n);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern void DisableProcessWindowsGhosting();
    [StructLayout(LayoutKind.Sequential)] struct Bin { public int Size; public long Bytes; public long Items; }
    [DllImport("shell32.dll", CharSet = CharSet.Unicode)] static extern int SHQueryRecycleBin(string root, ref Bin b);
    public static long[] RecycleBin() { var b = new Bin(); b.Size = Marshal.SizeOf(typeof(Bin)); return SHQueryRecycleBin(null, ref b) == 0 ? new long[] { b.Bytes, b.Items } : new long[] { 0, 0 }; }
    [DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr h, int a, ref int v, int s);
  }
  // Windows' own Disk Cleanup handlers (emptyvc.h). They can clean what a normal delete cannot, such as Windows.old.
  [ComImport, Guid("6E793361-73C6-11D0-8469-00AA00442901"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  public interface ICleanupCallback {
    [PreserveSig] int ScanProgress(long used, uint flags, IntPtr status);
    [PreserveSig] int PurgeProgress(long freed, long toFree, uint flags, IntPtr status);
  }
  [ComImport, Guid("8FCE5227-04DA-11d1-A004-00805F8ABE06"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  public interface ICleanup {
    [PreserveSig] int Initialize(IntPtr key, [MarshalAs(UnmanagedType.LPWStr)] string volume, out IntPtr name, out IntPtr text, out uint flags);
    [PreserveSig] int GetSpaceUsed(out long used, ICleanupCallback cb);
    [PreserveSig] int Purge(long toFree, ICleanupCallback cb);
    [PreserveSig] int ShowProperties(IntPtr hwnd);
    [PreserveSig] int Deactivate(out uint flags);
  }
  [ComImport, Guid("02b7e3ba-4db3-11d2-b2d9-00c04f8eec8c"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  public interface ICleanup2 {
    [PreserveSig] int Initialize(IntPtr key, [MarshalAs(UnmanagedType.LPWStr)] string volume, out IntPtr name, out IntPtr text, out uint flags);
    [PreserveSig] int GetSpaceUsed(out long used, ICleanupCallback cb);
    [PreserveSig] int Purge(long toFree, ICleanupCallback cb);
    [PreserveSig] int ShowProperties(IntPtr hwnd);
    [PreserveSig] int Deactivate(out uint flags);
    [PreserveSig] int InitializeEx(IntPtr key, [MarshalAs(UnmanagedType.LPWStr)] string volume, [MarshalAs(UnmanagedType.LPWStr)] string keyName, out IntPtr name, out IntPtr text, out IntPtr button, out uint flags);
  }
  class Quiet : ICleanupCallback { public int ScanProgress(long a, uint b, IntPtr c) { return 0; } public int PurgeProgress(long a, long b, uint c, IntPtr d) { return 0; } }
  public class DiskCleanup {
    public volatile bool Done; public long Bytes; public string Error;
    public static DiskCleanup Start(string handler, bool purge) {
      var j = new DiskCleanup();
      var t = new Thread(() => { try { j.Bytes = Run(handler, purge); } catch (Exception e) { j.Error = e.Message; } j.Done = true; });
      t.SetApartmentState(ApartmentState.STA); t.IsBackground = true; t.Start(); return j;
    }
    static long Run(string handler, bool purge) {
      using (var key = Registry.LocalMachine.OpenSubKey(@"SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\VolumeCaches\" + handler)) {
        var id = key == null ? null : key.GetValue(null) as string; if (id == null) return 0;
        object o = Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid(id))); var c = o as ICleanup; if (c == null) return 0;
        string drive = System.IO.Path.GetPathRoot(Environment.SystemDirectory); IntPtr a, b, d = IntPtr.Zero; uint f; long used; var cb = new Quiet();
        try {
          var c2 = o as ICleanup2; var h = key.Handle.DangerousGetHandle();
          int hr = c2 != null ? c2.InitializeEx(h, drive, handler, out a, out b, out d, out f) : c.Initialize(h, drive, out a, out b, out f);
          Marshal.FreeCoTaskMem(a); Marshal.FreeCoTaskMem(b); Marshal.FreeCoTaskMem(d);
          if (hr != 0 || c.GetSpaceUsed(out used, cb) < 0 || used <= 0) return 0;
          if (!purge) return used;
          hr = c.Purge(used, cb);
          if (hr < 0 && hr != unchecked((int)0x80030012)) throw new Exception("Windows stopped with code 0x" + hr.ToString("X8"));
          return used;
        } finally { try { c.Deactivate(out f); } catch { } Marshal.FinalReleaseComObject(o); }
      }
    }
  }
}
'@
}
function Invoke-DiskCleanup($Handlers, [switch]$Purge) {
    Add-Native; $sum = [long]0
    foreach ($h in $Handlers) {
        $job = [WinUlt.DiskCleanup]::Start($h, [bool]$Purge)
        while (-not $job.Done) { Step-Window; Start-Sleep -Milliseconds 30 }
        if ($job.Error) { if ($Purge) { throw $job.Error } } else { $sum += $job.Bytes }
    }
    $sum
}

# ---- Folders the user wants to keep, and what was done before
function Read-KeepList { $f = Join-Path $script:DataDir 'keep.txt'; $script:Keep = @(if (Test-Path -LiteralPath $f) { Get-Content -LiteralPath $f -Encoding UTF8 | ForEach-Object { $_.Trim().TrimEnd('\') } | Where-Object { $_ } }) }
function Save-KeepList($Folders) { New-DataDir; $script:Keep = @($Folders | Where-Object { $_ } | Select-Object -Unique); [IO.File]::WriteAllLines((Join-Path $script:DataDir 'keep.txt'), [string[]]$script:Keep) }
function Test-Kept($Path) { foreach ($k in $script:Keep) { if ($Path -eq $k -or $Path.StartsWith("$k\", [StringComparison]::OrdinalIgnoreCase)) { return $true } }; $false }
function Add-History($What, [int]$Count, [long]$Freed) {
    New-DataDir
    [pscustomobject]@{ When = (Get-Date -Format 'yyyy-MM-dd HH:mm'); What = $What; Count = $Count; Freed = $Freed } | ConvertTo-Json -Compress | Out-File (Join-Path $script:DataDir 'history.jsonl') -Append -Encoding UTF8
}
function Get-History {
    $f = Join-Path $script:DataDir 'history.jsonl'
    if (Test-Path -LiteralPath $f) { Get-Content -LiteralPath $f -Encoding UTF8 -Tail 500 | ForEach-Object { try { $_ | ConvertFrom-Json } catch { } } }
}

# ---- Community rules (Winapp2.ini, CC BY-SA 4.0, github.com/MoscaDotTo/Winapp2). Not included; the user can download it.
$script:RulesUrl = 'https://raw.githubusercontent.com/MoscaDotTo/Winapp2/master/Winapp2.ini'
function Get-CommunityRules {
    New-DataDir; $f = Join-Path $script:DataDir 'Winapp2.ini'
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $old = $ProgressPreference; $ProgressPreference = 'SilentlyContinue'
    try { Invoke-WebRequest $script:RulesUrl -OutFile "$f.new" -UseBasicParsing -TimeoutSec 60 } finally { $ProgressPreference = $old }
    $text = [IO.File]::ReadAllText("$f.new")
    if ($text.Length -lt 100KB -or $text -notmatch '(?m)^; Version:' -or $text -notmatch '(?m)^FileKey1=') { Remove-Item -LiteralPath "$f.new"; throw 'The download was not a rules file' }
    Move-Item -LiteralPath "$f.new" $f -Force
}
# Never deleted by a community rule, whatever the rule says.
$script:PrivateData = 'Login Data|Bookmarks|Favorites|Web Data|logins\.json|key\d\.db|Cookie|Saved ?Games?|\\Saves?\\|\\Backups?\\|wallet|Local Storage|IndexedDB|Session|Auto ?Fill|Local State|Preferences|password|History|\\Profiles?\.'
$script:JunkNames = 'cache|\\logs?(\\|\||$)|\.log|_log|log\.txt|\\te?mp(\\|\||$)|\.te?mp|crash|dump|\.dmp|telemetry|thumb|shader'
# Only caches, logs, temporary files and crash reports, and only below the normal program data folders. Anything unusual is left out.
function Read-CommunityRules($File) {
    if (-not (Test-Path -LiteralPath $File)) { return }
    $stamp = "$File $((Get-Item -LiteralPath $File).LastWriteTimeUtc.Ticks)"
    if ($script:RuleStamp -eq $stamp) { return $script:RuleCache }
    $text = [IO.File]::ReadAllText($File); $x86 = "${env:ProgramFiles(x86)}"
    foreach ($v in @{ LocalLowAppData = "$env:USERPROFILE\AppData\LocalLow"; Documents = [Environment]::GetFolderPath('MyDocuments'); LocalAppData = $env:LOCALAPPDATA; AppData = $env:APPDATA; ProgramData = $env:ProgramData
        CommonAppData = $env:ProgramData; CommonProgramFiles = $env:CommonProgramFiles; UserProfile = $env:USERPROFILE; SystemDrive = $env:SystemDrive; WinDir = $env:SystemRoot; SystemRoot = $env:SystemRoot }.GetEnumerator()) {
        $text = [regex]::Replace($text, "%$($v.Key)%", $v.Value.Replace('$', '$$'), 'IgnoreCase')
    }
    $inside = [string[]]@(@($env:LOCALAPPDATA, $env:APPDATA, "$env:USERPROFILE\AppData\LocalLow", $env:ProgramData, $env:ProgramFiles, $x86) | Where-Object { $_ } | ForEach-Object { "$_\" })
    # Programs this app already cleans itself.
    $ours = '\\(Google\\Chrome|BraveSoftware|Microsoft\\Edge|Vivaldi|Chromium|YandexBrowser|Mozilla\\Firefox|librewolf|Waterfox|zen|Opera Software|discord\w*|Slack|Steam|Spotify|Roblox|NVIDIA|NVIDIA Corporation|AMD|Code|Cursor|EpicGamesLauncher|pip|npm-cache|NuGet)[\\*]'
    $found = New-Object System.Collections.ArrayList
    foreach ($block in [regex]::Split($text, '(?m)^(?=\[)')) {
        # Rules with exceptions are skipped instead of guessed at.
        if ($block.Length -lt 9 -or $block[0] -ne '[' -or $block -notmatch '\nFileKey' -or $block -match '\n(ExcludeKey|DetectOS|SpecialDetect)') { continue }
        $here = $false
        foreach ($m in [regex]::Matches($block, '(?m)^DetectFile\d*=(.+?)\\?\r?$')) {
            $d = $m.Groups[1].Value
            foreach ($x in $(if ($d.StartsWith('%ProgramFiles%', 'OrdinalIgnoreCase')) { "$env:ProgramFiles$($d.Substring(14))"; if ($x86) { "$x86$($d.Substring(14))" } } else { $d })) {
                if ($x.Contains('*') -or $x.Contains('?')) {
                    # Most of these are absent: only search when the folder before the first star exists.
                    $base = $x.Substring(0, $x.IndexOfAny('*?')); $base = $base.Substring(0, [Math]::Max(0, $base.LastIndexOf('\')))
                    $here = $base -and [IO.Directory]::Exists($base) -and (Test-Path -Path $x -ErrorAction SilentlyContinue)
                } else { $here = [IO.Directory]::Exists($x) -or [IO.File]::Exists($x) }
                if ($here) { break }
            }
            if ($here) { break }
        }
        if (-not $here) { foreach ($m in [regex]::Matches($block, '(?m)^Detect\d*=HK(CU|LM)\\([^|*?\r\n]+)')) {
            $k = $null; try { $k = $(if ($m.Groups[1].Value -eq 'CU') { [Microsoft.Win32.Registry]::CurrentUser } else { [Microsoft.Win32.Registry]::LocalMachine }).OpenSubKey($m.Groups[2].Value) } catch { }
            if ($k) { $k.Close(); $here = $true; break } } }
        if (-not $here) { continue }
        $rules = @(foreach ($m in [regex]::Matches($block, '(?m)^FileKey\d+=([^|\r\n]+)\|([^|\r\n]+)(?:\|(RECURSE|REMOVESELF))?\r?$')) {
            $d = $m.Groups[1].Value.TrimEnd('\')
            foreach ($root in $(if ($d.StartsWith('%ProgramFiles%', 'OrdinalIgnoreCase')) { "$env:ProgramFiles$($d.Substring(14))"; if ($x86) { "$x86$($d.Substring(14))" } } else { $d })) {
                if ($root -match '%|\.\.|/' -or "$root\" -match $ours -or -not ($inside | Where-Object { $root.StartsWith($_, [StringComparison]::OrdinalIgnoreCase) })) { continue }
                foreach ($pat in $m.Groups[2].Value -split ';') {
                    if (-not $pat -or $pat -match '[\\/:"<>]' -or "$root\$pat" -match $script:PrivateData -or "$root|$pat" -notmatch $script:JunkNames) { continue }
                    "$root|$pat|0|$(if (-not $m.Groups[3].Success) { 'flat' })|guard"
                } } })
        if (-not $rules.Count) { continue }
        $warn = [regex]::Match($block, '(?m)^Warning=(.+?)\r?$').Groups[1].Value
        [void]$found.Add([pscustomobject]@{ Name = [regex]::Match($block, '^\[(.+?)\s*\*?\]').Groups[1].Value; Rules = @($rules | Select-Object -Unique); Note = $(if ($warn) { $warn } else { 'Community rule for a program you have; check the file list first' }) })
    }
    $script:RuleStamp = $stamp; $script:RuleCache = @($found); $script:RuleCache
}

# ---- Clean up: for regular use
# File rules are folder|pattern|days|flat. Files are taken only if made and changed more than that many days ago.
# "flat" looks in that one folder only. Links are never followed.
$script:CleanCatalog = New-Object System.Collections.ArrayList
$script:RunKeys = @(
    @{ Name = 'HKCU'; Run = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'; Approved = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run' }
    @{ Name = 'HKLM'; Run = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run'; Approved = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run' }
    @{ Name = 'HKLM32'; Run = 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run'; Approved = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run32' }
)
$script:UninstallKeys = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall', 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall'
$script:KeepStartup = '^(SecurityHealth|WindowsDefender|RtkAud.*|RtHDV.*)$'
$script:CleanTask = 'WinUltimate daily clean'

function Add-Clean($Group, $Kind, $Name, $Targets, $Note, $Running) {
    $i = [pscustomobject]@{ Id = "$Kind/$Name"; Level = $Group; Kind = $Kind; Name = $Name; Targets = @($Targets); Note = $Note; Requires = @(); Running = @($Running | Where-Object { $_ }); Size = [long]0; Count = 0; Top = @(); Show = $false }
    [void]$script:CleanCatalog.Add($i)
}
function Initialize-CleanCatalog {
    $script:CleanCatalog.Clear()
    $L = $env:LOCALAPPDATA; $R = $env:APPDATA; $W = $env:SystemRoot; $P = $env:ProgramData; $LL = "$env:USERPROFILE\AppData\LocalLow"
    $steam = "$(Get-RegValue 'HKCU:\Software\Valve\Steam' 'SteamPath')" -replace '/', '\'
    if ($steam -notmatch '^[A-Za-z]:\\.+') { $steam = "${env:ProgramFiles(x86)}\Steam" }

    $g = 'Everyday cleaning'
    Add-Clean $g files 'Temporary files' "$env:TEMP|*|7", "$W\Temp|*|7" 'Only files older than a week'
    Add-Clean $g files 'Crash reports' "$L\CrashDumps|*|7", "$L\Microsoft\Windows\WER|*|7", "$P\Microsoft\Windows\WER|*|7", "$W\Minidump|*|7", "$W\LiveKernelReports|*|7", "$W|MEMORY.DMP|7|flat",
        "$L\*\*\User Data\Crashpad\reports|*|7", "$R\discord\Crashpad\reports|*|7", "$steam\dumps|*|7" 'Only reports older than a week'
    Add-Clean $g files 'Old log files' "$W\Logs\CBS|*|7", "$W\Logs\DISM|*|7", "$W\Logs\WindowsUpdate|*|7", "$L\Roblox\logs|*|7", "$steam\logs|*|7", "$R\discord\logs|*|7", "$L\EpicGamesLauncher\Saved\Logs|*|7", "$R\.minecraft\logs|*|7", "$L\Riot Games\Riot Client\Logs|*|7" 'Only logs older than a week'

    $g = 'Frees more space'
    Add-Clean $g files 'Old game graphics caches' "$L\NVIDIA\DXCache|*|30", "$L\NVIDIA\GLCache|*|30", "$LL\NVIDIA\PerDriverVersion|*|30", "$P\NVIDIA Corporation\NV_Cache|*|30",
        "$L\AMD\DxCache|*|30", "$L\AMD\DxcCache|*|30", "$L\AMD\VkCache|*|30", "$LL\Intel\ShaderCache|*|30", "$L\D3DSCache|*|30" 'Unchanged for 30 days; a game may stutter once while it rebuilds'
    $browsers = @(@('Brave', "$L\BraveSoftware\Brave-Browser\User Data", 'brave'), @('Chrome', "$L\Google\Chrome\User Data", 'chrome'), @('Edge', "$L\Microsoft\Edge\User Data", 'msedge'), @('Vivaldi', "$L\Vivaldi\User Data", 'vivaldi'), @('Chromium', "$L\Chromium\User Data", 'chrome'), @('Yandex Browser', "$L\Yandex\YandexBrowser\User Data", 'browser'))
    $script:Browsers = $browsers
    foreach ($b in $browsers) {
        $n, $base, $exe = $b
        Add-Clean $g files "$n cache" @(@('ShaderCache', 'GrShaderCache', 'GraphiteDawnCache', 'GPUPersistentCache', 'component_crx_cache', 'extensions_crx_cache' | ForEach-Object { "$base\$_|*|0" }) +
            @(foreach ($pr in 'Default', 'Profile *') { 'Cache', 'Code Cache', 'GPUCache', 'DawnGraphiteCache', 'DawnWebGPUCache' | ForEach-Object { "$base\$pr\$_|*|0" } })) 'Sites load a little slower the first time; you stay signed in' $exe
        Add-Clean $g files "$n AI model" "$base\OptGuideOnDeviceModel|*|0", "$base\OptGuideOnDeviceClassifierModel|*|0" 'Used by built-in AI features; may download again' $exe
    }
    Add-Clean $g files 'Firefox cache' 'cache2', 'startupCache', 'thumbnails', 'jumpListCache' 'Sites load a little slower the first time; you stay signed in' 'firefox'
    $ff = $script:CleanCatalog[$script:CleanCatalog.Count - 1]; $ff.Targets = @($ff.Targets | ForEach-Object { "$L\Mozilla\Firefox\Profiles\*\$_|*|0" })
    foreach ($b in @('LibreWolf', 'librewolf', 'librewolf'), @('Waterfox', 'Waterfox', 'waterfox'), @('Zen', 'zen', 'zen')) { Add-Clean $g files "$($b[0]) cache" @('cache2', 'startupCache', 'thumbnails', 'jumpListCache' | ForEach-Object { "$L\$($b[1])\Profiles\*\$_|*|0" }) 'You stay signed in' $b[2] }
    $web = 'Cache', 'Code Cache', 'GPUCache', 'DawnGraphiteCache', 'DawnWebGPUCache'
    foreach ($a in @('Opera', "$L\Opera Software\Opera*", 'opera'), @('Discord', "$R\discord*", 'Discord,DiscordPTB,DiscordCanary'), @('Slack', "$R\Slack", 'slack'), @('VS Code', "$R\Code", 'Code'), @('Cursor', "$R\Cursor", 'Cursor')) {
        Add-Clean $g files "$($a[0]) cache" @($web | ForEach-Object { "$($a[1])\$_|*|0" }) 'You stay signed in' ($a[2] -split ',')
    }
    Add-Clean $g files 'Steam cache' @(@($web | ForEach-Object { "$L\Steam\htmlcache\$_|*|0"; "$L\Steam\htmlcache\Default\$_|*|0" }) + "$steam\appcache\httpcache|*|0") 'Store pages only, not your games' 'steam'
    Add-Clean $g files 'Epic Games cache' @($web | ForEach-Object { "$L\EpicGamesLauncher\Saved\webcache*\$_|*|0" }) 'Store pages only, not your games' 'EpicGamesLauncher'
    Add-Clean $g files 'Teams cache' @($web | ForEach-Object { "$L\Packages\MSTeams_8wekyb3d8bbwe\LocalCache\Microsoft\MSTeams\EBWebView\*\$_|*|0" }) 'You stay signed in' 'ms-teams'
    Add-Clean $g files 'Spotify cache' "$L\Spotify\Data|*|0" 'Songs stream again when you play them' 'Spotify'
    Add-Clean $g files 'Roblox installer files' "$L\Roblox\Downloads|*|0" 'The next Roblox update downloads more' 'RobloxPlayerBeta', 'RobloxStudioBeta', 'RobloxPlayerInstaller', 'RobloxStudioInstaller'
    $script:CleanCatalog[$script:CleanCatalog.Count - 1].Running = @('RobloxPlayerBeta', 'RobloxStudioBeta', 'RobloxPlayerInstaller', 'RobloxStudioInstaller')
    Add-Clean $g files 'Used Windows Update downloads' "$W\SoftwareDistribution\Download|*|7" 'Older than a week; Windows downloads again if needed'
    Add-Clean $g delivery 'Update sharing cache' "$W\ServiceProfiles\NetworkService\AppData\Local\Microsoft\Windows\DeliveryOptimization\Cache|*|0" 'Updates kept to share with other PCs'
    Add-Clean $g winclean 'Your previous Windows version' 'Previous Installations' 'The Windows.old folder; you can no longer go back to it'
    Add-Clean $g winclean 'Leftovers of Windows upgrades' 'Temporary Setup Files', 'Upgrade Discarded Files', 'Windows Upgrade Log Files' 'Not while an upgrade is running'
    Add-Clean $g winclean 'Old driver versions' 'Device Driver Packages' 'The drivers in use stay; you can no longer roll one back'
    Add-Clean $g files 'Graphics driver installers' "$env:SystemDrive\NVIDIA\DisplayDriver|*|7", "$env:SystemDrive\AMD\AMD-Software-Installer|*|7" 'Unpacked setup files, not the driver itself'
    Add-Clean $g files 'Picture thumbnails' "$L\Microsoft\Windows\Explorer|thumbcache_*.db|0|flat" 'Windows makes them again'
    Add-Clean $g files 'Developer download caches' "$L\pip\cache|*|0", "$L\npm-cache\_cacache|*|0", "$L\NuGet\v3-cache|*|0" 'pip, npm and NuGet download again when needed'
    Add-Clean $g files 'Old web page files of Windows apps' "$L\Microsoft\Windows\INetCache\IE|*|7", "$L\Microsoft\Windows\INetCache\Low|*|7" 'Older than a week'
    Add-Clean $g files 'Remote Desktop picture cache' "$L\Microsoft\Terminal Server Client\Cache|*|0" 'The next connection draws a little slower' 'mstsc'
    Add-Clean $g files 'NVIDIA update downloads' "$P\NVIDIA Corporation\Downloader|*|7" 'Setup files of drivers you already have'
    Add-Clean $g files 'Debug files of developer tools' "$env:TEMP\SymbolCache|*|0", "$L\Temp\SymbolCache|*|0", "$env:SystemDrive\Symbols|*.pdb|30" 'Visual Studio downloads them again'
    Add-Clean $g winclean 'Shop demo files' 'RetailDemo Offline Content' 'Only useful on a PC in a shop window'
    Add-Clean $g oldrestore 'Older restore points' 'older restore points' 'Keeps the newest one'
    Add-Clean $g bin 'Recycle Bin' 'recycle bin' 'Look inside first; this cannot be undone'
    Add-Clean $g files 'Copies made by Fix Windows Update' "$W\SoftwareDistribution.WinUltimate-old|*|0", "$W\System32\catroot2.WinUltimate-old|*|0" 'Delete them once updates work again'
    Add-Clean $g cleanup 'Old Windows update files' 'component cleanup' 'Takes several minutes; removes replaced versions only'

    $g = 'Privacy'
    foreach ($b in $browsers) {
        $n, $base, $exe = $b
        Add-Clean $g files "$n history" @(foreach ($pr in 'Default', 'Profile *') { 'History', 'History-journal', 'Visited Links', 'Top Sites', 'Top Sites-journal' | ForEach-Object { "$base\$pr|$_|0|flat" } }) 'Also clears the download list; bookmarks and passwords stay' $exe
        Add-Clean $g files "$n cookies" @(foreach ($pr in 'Default', 'Profile *') { 'Cookies', 'Cookies-journal' | ForEach-Object { "$base\$pr\Network|$_|0|flat" } }) 'Signs you out of every website' $exe
    }
    $x = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer'
    Add-Clean $g recent 'Recent files and searches' "$x\RecentDocs", "$x\RunMRU", "$x\TypedPaths", "$x\WordWheelQuery" 'Clears the lists, not the files; pinned items stay'

    $g = 'Checks and repair'
    Add-Clean $g tool 'Health report' 'report' 'Drives, crashes, startup programs and biggest files; changes nothing'
    Add-Clean $g tool 'Drive and battery health' 'drives' 'Wear and temperature of your drives, and how much a laptop battery still holds; changes nothing'
    Add-Clean $g tool 'Smoothness check' 'smooth' 'Finds what holds this PC back, such as a screen on a low refresh rate; changes nothing'
    Add-Clean $g tool 'Slow startup report' 'startup' 'Shows how long Windows takes to start and what slows it down; changes nothing'
    Add-Clean $g tool 'Find duplicate files' 'duplicates' 'Lists copies in your own folders; deletes nothing'
    Add-Clean $g tool 'List browser extensions' 'extensions' 'Shows which can read every website you visit; changes nothing'
    Add-Clean $g tool 'Quick virus scan' 'scan' 'Updates Windows Defender, then scans; a few minutes'
    Add-Clean $g tool 'Tune up drives' 'trim' 'TRIM for SSDs, defragment for hard drives'
    Add-Clean $g tool 'Check the Windows drive for errors' 'disk' 'Only looks; Windows keeps running'
    Add-Clean $g tool 'Repair Windows files' 'repair' 'Fixes damaged system files; 10 to 30 minutes'
    Add-Clean $g tool 'Fix my internet' 'internet' 'Resets the network settings of Windows; needs a restart'
    Add-Clean $g tool 'Fix Windows Update' 'update' 'For updates that get stuck or keep failing; a minute or two'
    Add-Clean $g tool 'Repair broken icons' 'icons' 'For white or wrong icons and pictures; File Explorer restarts'
    Add-Clean $g tool 'Reset the Microsoft Store' 'store' 'For a Store that does not load or download; your apps stay'
    Add-Clean $g tool 'Choose a DNS server' 'dnsserver' 'Can block harmful sites or ads; you can go back any time'
    Add-Clean $g tool 'Back up drivers' 'drivers' 'Copies your drivers to a folder you choose; can take a few minutes'
    Add-Clean $g tool 'Put saved drivers back' 'driversback' 'From a folder made by Back up drivers'
    Add-Clean $g tool 'Remove a Windows update' 'removeupdate' 'When something broke right after an update'
    Add-Clean $g tool 'Back up all of Windows' 'backupwin' 'A full copy of your Windows drive on another drive; can take an hour'
    Add-Clean $g tool 'Compress the Windows files' 'compact' 'Saves about 2 GB on a small drive; you can go back'
    Add-Clean $g tool 'All Windows features' 'features' 'Opens the list Windows has itself'
    Add-Clean $g tool 'Edit the hosts file' 'hosts' 'Saves a copy, then opens it in Notepad'
    Add-Clean $g tool 'Look inside a Windows image' 'wimlook' 'Lists the editions in a WIM or ESD file'
    Add-Clean $g tool 'Open an image as a folder' 'wimopen' 'To copy files out of a WIM file; nothing in it is changed'
    Add-Clean $g tool 'Close an opened image' 'wimclose' 'Removes the folder made by the tool above'
    Add-Clean $g tool 'Convert between WIM and ESD' 'wimconvert' 'ESD is smaller, WIM can be opened and edited; takes a while'
    Add-Clean $g tool 'Split an image for a USB stick' 'wimsplit' 'For sticks that cannot hold files above 4 GB'
    Add-Clean $g tool 'Update programs' 'apps' 'Shows what has a new version; you choose what to update'
    Add-Clean $g tool 'App permissions' 'access' 'Which apps can use your camera, microphone and location'
    Add-Clean $g tool 'Restore points' 'points' 'Make, see and delete the points Windows can go back to'
    Add-Clean $g tool 'Delete files for good' 'shred' 'Writes over private files before deleting them; for hard disks'
    Add-Clean $g tool 'Clear the DNS cache' 'dns' 'Helps when one website will not open'
    Add-Clean $g tool 'Installed apps in Windows Settings' 'uninstall' 'Also lists apps from the Microsoft Store'
    foreach ($c in @(Read-CommunityRules (Join-Path $script:DataDir 'Winapp2.ini'))) { Add-Clean 'More apps' files $c.Name $c.Rules $c.Note }
}

# ---- Clean up: files
function Test-SafeFolder($Path) {
    try {
        $d = New-Object IO.DirectoryInfo $Path
        if (-not $d.Exists -or -not $d.Parent) { return $false }
        while ($d) { if ($d.Parent -and ($d.Attributes -band [IO.FileAttributes]::ReparsePoint)) { return $false }; $d = $d.Parent }
        $true
    } catch { $false }
}
function Get-JunkFiles($Rule) {
    $root, $pattern, $days, $flat, $guard = $Rule -split '\|'
    Add-Native
    $folders = if ($root -match '[*?]') { @(Get-Item -Path $root -Force -ErrorAction SilentlyContinue | Where-Object PSIsContainer | ForEach-Object FullName) } else { @($root) }
    foreach ($f in $folders) {
        if (-not (Test-SafeFolder $f)) { continue }
        # A whole-tree rule must never start at one of these, whatever TEMP is set to.
        if (-not $flat -and $f.TrimEnd('\') -in $env:SystemRoot, $env:USERPROFILE, $env:ProgramFiles, ${env:ProgramFiles(x86)}, $env:ProgramData, $env:LOCALAPPDATA, $env:APPDATA, "$env:SystemRoot\System32", (Split-Path $env:USERPROFILE)) { continue }
        $found = [WinUlt.Junk]::Find($f, $pattern, [int]$days, [bool]$flat)
        if ($script:Keep.Count -or $guard) { foreach ($x in $found) { if (-not (($script:Keep.Count -and (Test-Kept $x.FullName)) -or ($guard -and $x.FullName -match $script:PrivateData))) { $x } } } else { $found }
    }
}
function Remove-JunkFiles($Rules) {
    $freed = [long]0
    foreach ($r in $Rules) {
        foreach ($x in @(Get-JunkFiles $r)) {
            $n = $x.Length
            try { if ($x.IsReadOnly) { $x.IsReadOnly = $false }; [IO.File]::Delete($x.FullName); $freed += $n } catch { }
        }
    }
    $freed
}
function Format-Size([long]$Bytes) { if ($Bytes -ge 1GB) { '{0:N1} GB' -f ($Bytes / 1GB) } elseif ($Bytes -ge 1MB) { '{0:N0} MB' -f ($Bytes / 1MB) } else { '{0:N0} KB' -f [Math]::Ceiling($Bytes / 1KB) } }
function Format-Count([int]$n, $Word) { "$n $Word$(if ($n -ne 1) { 's' })" }
function Get-OpenApps($Item) { @(Get-Process -Name $Item.Running -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Name -Unique) }

# ---- Clean up: startup programs and registry leftovers
$script:StartFolders = @(
    @{ Name = 'USERDIR'; Folder = [Environment]::GetFolderPath('Startup'); Approved = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\StartupFolder' }
    @{ Name = 'ALLDIR'; Folder = [Environment]::GetFolderPath('CommonStartup'); Approved = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\StartupFolder' }
)
$script:StoreStart = 'HKCU:\Software\Classes\Local Settings\Software\Microsoft\Windows\CurrentVersion\AppModel\SystemAppData'
function Get-ApprovedState($Key, $Name) {
    # Read directly: a function would unroll the byte array.
    $state = [Microsoft.Win32.Registry]::GetValue(($Key -replace '^HKCU:', 'HKEY_CURRENT_USER' -replace '^HKLM:', 'HKEY_LOCAL_MACHINE'), $Name, $null)
    -not ($state -is [byte[]] -and ($state[0] -band 1))
}
function Get-StartupEntries {
    foreach ($k in $script:StartFolders) {
        if (($script:SkipUserSettings -and $k.Name -eq 'USERDIR') -or -not $k.Folder -or -not [IO.Directory]::Exists($k.Folder)) { continue }
        foreach ($f in [IO.Directory]::GetFiles($k.Folder)) {
            $n = [IO.Path]::GetFileName($f); if ($n -eq 'desktop.ini') { continue }
            [pscustomobject]@{ Key = $null; Name = [IO.Path]::GetFileNameWithoutExtension($n); Command = $f; On = (Get-ApprovedState $k.Approved $n); Id = "$($k.Name)|$n" }
        }
    }
    if (-not $script:SkipUserSettings) {
        $root = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($script:StoreStart.Substring(6))
        if ($root) {
            foreach ($app in $root.GetSubKeyNames()) {
                $a = $root.OpenSubKey($app); if (-not $a) { continue }
                foreach ($t in $a.GetSubKeyNames()) {
                    $x = $a.OpenSubKey($t); $state = if ($x) { $x.GetValue('State') }
                    # 0 and 1 are off, 2 is on. 3 and 4 are set by a company policy and stay as they are.
                    if ($state -is [int] -and $state -in 0, 1, 2 -and $null -ne $x.GetValue('LastDisabledTime')) { [pscustomobject]@{ Key = $null; Name = ($app -replace '_[^_]+$', '' -replace '^(Microsoft\.Windows|\w+)\.', ''); Command = "$app, $t"; On = $state -eq 2; Id = "STORE|$app\$t" } }
                    if ($x) { $x.Close() }
                }
                $a.Close()
            }
            $root.Close()
        }
    }
    foreach ($k in $script:RunKeys) {
        if ($script:SkipUserSettings -and $k.Name -eq 'HKCU') { continue }
        $key = Get-Item -LiteralPath $k.Run -ErrorAction SilentlyContinue
        if (-not $key) { continue }
        foreach ($n in $key.GetValueNames()) {
            if (-not $n) { continue }
            [pscustomobject]@{ Key = $k; Name = $n; Command = "$($key.GetValue($n))"; On = (Get-ApprovedState $k.Approved $n); Id = "$($k.Name)|$n" }
        }
    }
}
function Set-StartupEntry($Id, [bool]$On) {
    $where, $name = $Id -split '\|', 2
    if ($where -eq 'STORE') { if ($null -eq (Get-RegValue "$($script:StoreStart)\$name" 'State')) { throw 'This app no longer starts with Windows' }; Set-RegValue "$($script:StoreStart)\$name" 'State' $(if ($On) { 2 } else { 1 }); return }
    $k = @($script:RunKeys) + @($script:StartFolders) | Where-Object { $_.Name -eq $where }
    $bytes = New-Object byte[] 12; $bytes[0] = if ($On) { 2 } else { 3 }
    if (-not $On) { [BitConverter]::GetBytes((Get-Date).ToFileTime()).CopyTo($bytes, 4) }
    if (-not (Test-Path -LiteralPath $k.Approved)) { [void](New-Item -Path $k.Approved -Force) }
    Set-ItemProperty -LiteralPath $k.Approved -Name $name -Value $bytes -Type Binary
}
# True only when a file on a working local drive is certainly gone. "Access denied" does not count as gone.
function Test-Gone($Path) {
    if ($Path -notmatch '^[A-Za-z]:\\' -or $Path -like '*\WindowsApps\*') { return $false }
    try { $drive = New-Object IO.DriveInfo $Path.Substring(0, 1); if ($drive.DriveType -ne 'Fixed' -or -not $drive.IsReady) { return $false } } catch { return $false }
    try { [void][IO.File]::GetAttributes($Path); $false } catch [IO.FileNotFoundException] { $true } catch [IO.DirectoryNotFoundException] { $true } catch { $false }
}
function Get-ProgramPath($Command) {
    $c = [Environment]::ExpandEnvironmentVariables("$Command").Trim()
    if ($c -match '^"([^"]+)"') { $Matches[1] } elseif ($c -match '^(.+?\.(exe|com|bat|cmd))(\s|$)') { $Matches[1] }
}
$script:FirewallKey = 'HKLM:\SYSTEM\CurrentControlSet\Services\SharedAccess\Parameters\FirewallPolicy\FirewallRules'
# id = kind|key|value name. Only entries where the program itself is certainly gone.
function Get-Leftovers {
    foreach ($e in @(Get-StartupEntries | Where-Object Key)) {
        $p = Get-ProgramPath $e.Command
        if ($p -and (Test-Gone $p)) { [pscustomobject]@{ Name = "Startup entry: $($e.Name)"; Target = "value|$($e.Key.Run)|$($e.Name)"; Note = "Points to a missing file: $p" } }
    }
    foreach ($root in $script:UninstallKeys) {
        if ($script:SkipUserSettings -and $root -like 'HKCU:*') { continue }
        foreach ($k in @(Get-ChildItem -LiteralPath $root -ErrorAction SilentlyContinue)) {
            $un = "$($k.GetValue('UninstallString'))"; $at = "$($k.GetValue('InstallLocation'))".Trim('" ')
            # Windows Installer keeps its own records, so those entries are always left alone.
            if (-not $k.GetValue('DisplayName') -or $k.GetValue('WindowsInstaller') -eq 1 -or $un -match 'msiexec' -or -not $at) { continue }
            $p = Get-ProgramPath $un
            if ($p -and (Test-Gone $p) -and (Test-Gone $at)) { [pscustomobject]@{ Name = "Installed app: $($k.GetValue('DisplayName'))"; Target = "key|$root\$($k.PSChildName)|"; Note = "Its folder and uninstaller are gone: $at" } }
        }
    }
    $k = Get-Item -LiteralPath $script:FirewallKey -ErrorAction SilentlyContinue
    foreach ($n in @(if ($k) { $k.GetValueNames() })) {
        $m = [regex]::Match("$($k.GetValue($n))", '(?i)\|App=([^|]+)\|(?:.*?\|)?Name=([^|]*)'); if (-not $m.Success -or $n -match '\|') { continue }
        $p = [Environment]::ExpandEnvironmentVariables($m.Groups[1].Value)
        if (Test-Gone $p) { [pscustomobject]@{ Name = "Firewall rule: $(if ($m.Groups[2].Value -and $m.Groups[2].Value -notlike '@*') { $m.Groups[2].Value } else { [IO.Path]::GetFileName($p) })"; Target = "value|$($script:FirewallKey)|$n"; Note = "For a missing program: $p" } }
    }
}
function Remove-Leftover($Target) {
    $kind, $key, $value = $Target -split '\|', 3
    New-DataDir
    $file = Join-Path $script:DataDir ('leftover-{0}-{1}.reg' -f (Get-Date -Format 'yyyyMMdd-HHmmss'), [guid]::NewGuid().ToString('N').Substring(0, 6))
    [void](& reg.exe export ($key -replace ':', '') $file /y)
    if ($LASTEXITCODE -or -not (Test-Path -LiteralPath $file)) { throw 'No backup could be made, so nothing was removed' }
    if ($kind -eq 'value') { Remove-ItemProperty -LiteralPath $key -Name $value } else { Remove-Item -LiteralPath $key -Recurse -Force }
}

# ---- Shortcuts, empty folders and installer files of programs that are gone
$script:LinkFolders = @('Desktop', 'CommonDesktopDirectory', 'StartMenu', 'CommonStartMenu' | ForEach-Object { [Environment]::GetFolderPath($_) })
function Get-DeadShortcuts {
    $sh = New-Object -ComObject WScript.Shell
    foreach ($f in @(Get-OwnFiles $script:LinkFolders 0 10 | Where-Object Extension -eq '.lnk')) {
        $to = try { $sh.CreateShortcut($f.FullName).TargetPath } catch { }
        if (-not $to -or (Test-Kept $f.FullName) -or -not (Test-Gone $to)) { continue }
        # Windows sometimes mixes up its two program folders, so look in both.
        $x86 = ${env:ProgramFiles(x86)}; $other = if ($x86 -and $to -like "$x86\*") { $env:ProgramFiles + $to.Substring($x86.Length) } elseif ($x86 -and $to -like "$env:ProgramFiles\*") { $x86 + $to.Substring($env:ProgramFiles.Length) }
        if ($other -and -not (Test-Gone $other)) { continue }
        [pscustomobject]@{ Name = "Shortcut: $($f.BaseName)"; Target = $f.FullName; Note = "Points to a missing file: $to" }
    }
}
# ---- Programs that start themselves through Task Scheduler
$script:BrowserFiles = '\\(GoogleUpdater|Google\\Update|BraveSoftware|Mozilla|Opera|Vivaldi|LibreWolf)'
# Leaves out Windows, drivers, security programs and browsers, whose updates keep you safe.
function Get-StartupTasks {
    $s = New-Object -ComObject Schedule.Service; $s.Connect(); $todo = New-Object Collections.Stack; $todo.Push($s.GetFolder('\'))
    while ($todo.Count) {
        $f = $todo.Pop(); foreach ($x in $f.GetFolders(0)) { if ($x.Path -ne '\Microsoft') { $todo.Push($x) } }
        foreach ($t in $f.GetTasks(1)) {
            try {
                $d = $t.Definition; $a = @($d.Actions | Where-Object Type -eq 0)[0]
                if ($t.Name -like 'WinUltimate*' -or -not $a -or -not @($d.Triggers | Where-Object { $_.Type -in 1, 2, 3, 4, 5, 6, 8, 9, 11 }).Count) { continue }
                $file = [Environment]::ExpandEnvironmentVariables("$($a.Path)").Trim('" '); if ($file -notmatch '^[A-Za-z]:\\' -or $file.StartsWith("$env:SystemRoot\", [StringComparison]::OrdinalIgnoreCase)) { continue }
                $maker = try { "$([Diagnostics.FileVersionInfo]::GetVersionInfo($file).CompanyName)".Trim() } catch { '' }
                if ($maker -match '^Microsoft' -or "$($t.Name) $maker" -match $script:KeepServices -or $file -match $script:BrowserFiles) { continue }
                $when = @($d.Triggers | ForEach-Object { if ($_.Type -in 8, 9, 11) { 'when Windows starts' } else { 'on a timer' } } | Select-Object -Unique) -join ' and '
                [pscustomobject]@{ Path = $t.Path; Name = ($t.Name -replace '[-_ ]?\{?[0-9A-Fa-f]{8}(-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}\}?', '' -replace '[-_ ]?S-1-5-21[-\d]+', ''); Maker = $maker; File = $file; When = $when; On = [bool]$t.Enabled }
            } catch { }
        }
    }
}
# Only tasks this app stopped are offered again; many programs ship some that are off on purpose.
function Get-StoppedList { $f = Join-Path $script:DataDir 'tasks.txt'; @(if (Test-Path -LiteralPath $f) { Get-Content -LiteralPath $f -Encoding UTF8 | Where-Object { $_ } }) }
function Get-StoppedTasks { $l = @(Get-StoppedList); if ($l) { @(Get-StartupTasks | Where-Object { -not $_.On -and $_.Path -in $l }) } }
function Set-StartupTask($Path, [bool]$On) {
    if (-not @(Get-StartupTasks | Where-Object Path -eq $Path)) { throw 'This task is gone' }
    Set-TaskEnabled $Path $On; New-DataDir
    $l = @(Get-StoppedList | Where-Object { $_ -ne $Path }); if (-not $On) { $l += $Path }; [IO.File]::WriteAllLines((Join-Path $script:DataDir 'tasks.txt'), [string[]]$l)
}
$script:EmptyKeep = '^(\.|Microsoft|Windows|Common Files|Package|Temp|Programs$|VirtualStore|Reference Assemblies|MSBuild|ModifiableWindowsApps|USO|ssh$|regid\.|SoftwareDistribution|ConnectedDevicesPlatform|PlaceholderTile|D3DSCache|PeerDist|Publishers|CrashDumps|Comms$|Application Data|Uninstall Information|WinUltimate|NVIDIA|AMD|Intel|Internet Explorer|Desktop$|Documents$|Start Menu|Templates)'
$script:EmptyPlaces = @($env:ProgramFiles, ${env:ProgramFiles(x86)}, $env:ProgramData, $env:LOCALAPPDATA, $env:APPDATA)
# True when there is not a single file or link anywhere below, and nothing changed for a month.
function Test-EmptyTree([IO.DirectoryInfo]$Dir) {
    if ($Dir.LastWriteTime -gt (Get-Date).AddDays(-30) -or $Dir.CreationTime -gt (Get-Date).AddDays(-30) -or [int]$Dir.Attributes -band 0x406) { return $false }
    try { foreach ($x in $Dir.EnumerateFileSystemInfos()) { if ($x -isnot [IO.DirectoryInfo] -or -not (Test-EmptyTree $x)) { return $false } } } catch { return $false }
    $true
}
function Get-EmptyFolders {
    foreach ($p in $script:EmptyPlaces | Where-Object { $_ -and [IO.Directory]::Exists($_) }) {
        foreach ($d in (New-Object IO.DirectoryInfo $p).GetDirectories()) { if ($d.Name -notmatch $script:EmptyKeep -and -not (Test-Kept $d.FullName) -and (Test-EmptyTree $d)) { $d.FullName } }
        Step-Window
    }
}
# Windows only deletes a folder this way when it is empty, so a file that appeared meanwhile is safe.
function Remove-EmptyTree($Path) { foreach ($d in [IO.Directory]::GetDirectories($Path)) { Remove-EmptyTree $d }; [IO.Directory]::Delete($Path) }
# Windows keeps the installer of every program. A file no installed program or patch points to is left over.
$script:InstallerDir = "$env:SystemRoot\Installer"; $script:InstallerKey = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Installer\UserData'
function Get-OrphanInstallers {
    $used = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    try {
        # Any part that cannot be read could name a file, so then nothing counts as left over.
        foreach ($owner in Get-ChildItem -LiteralPath $script:InstallerKey -ErrorAction Stop) {
            foreach ($part in 'Products', 'Patches') {
                $k = $owner.OpenSubKey($part); if (-not $k) { continue }
                foreach ($n in $k.GetSubKeyNames()) { $x = $k.OpenSubKey($(if ($part -eq 'Products') { "$n\InstallProperties" } else { $n })); if ($x) { $v = "$($x.GetValue('LocalPackage'))"; if ($v) { [void]$used.Add((Split-Path $v -Leaf)) }; $x.Close() } }
                $k.Close()
            }
        }
        if (-not $used.Count) { return }
        $old = (Get-Date).AddDays(-30)
        Get-ChildItem -LiteralPath $script:InstallerDir -File -Force -ErrorAction Stop | Where-Object { $_.Extension -in '.msi', '.msp' -and -not $used.Contains($_.Name) -and $_.LastWriteTime -lt $old -and $_.CreationTime -lt $old }
    } catch { }
}

# ---- Uninstall programs: runs each program's own uninstaller, then looks for what it left behind
$script:Helpers = 'Redistributable|Runtime|\.NET|DirectX|Driver|Chipset|PhysX|GameInput|WebView2|Visual Studio Installer|Compatibility Fix|Vulkan|\bSDK\b'
# Folder names that say nothing about which program they belong to, or that belong to many.
$script:SharedNames = @('app', 'apps', 'application', 'applications', 'bin', 'cache', 'classes', 'client', 'clients', 'common', 'commonfiles', 'common7', 'companion', 'config', 'data', 'default', 'desktop', 'documents', 'downloads', 'drivers', 'driver', 'game', 'games', 'installer', 'intel', 'amd', 'launcher', 'local', 'logs', 'microsoft', 'google', 'nvidia', 'nvidiacorporation', 'mozilla', 'packagecache', 'packages', 'policies', 'program', 'programdata', 'programfiles', 'programfilesx86', 'programs', 'realtek', 'registeredapplications', 'roaming', 'software', 'startmenu', 'steam', 'steamapps', 'steamlibrary', 'system32', 'temp', 'tools', 'update', 'updater', 'users', 'windows', 'windowsapps', 'windowsnt', 'wow6432node', 'odbc', 'khronos', 'python')
function Get-PlainName($Name) { ("$Name" -replace '[^\p{L}\p{Nd}]', '').ToLowerInvariant() }
# Returns the program and its arguments. Paths with spaces are often written without quotes.
function Split-Command($Command) {
    $c = [Environment]::ExpandEnvironmentVariables("$Command").Trim()
    if ($c -match '^"([^"]+)"\s*(.*)$') { $Matches[1]; $Matches[2] } elseif ($c -match '^(.+?\.(?:exe|com|bat|cmd))(?:\s+(.*))?$') { $Matches[1]; "$($Matches[2])" }
}
function Get-Programs {
    foreach ($root in $script:UninstallKeys) {
        $own = $root -like 'HKCU:*'; if ($own -and $script:SkipUserSettings) { continue }
        foreach ($k in @(Get-ChildItem -LiteralPath $root -ErrorAction SilentlyContinue)) {
            $name = "$($k.GetValue('DisplayName'))".Trim(); $cmd = "$($k.GetValue('UninstallString'))".Trim()
            if (-not $name -or $k.GetValue('SystemComponent') -eq 1 -or $k.GetValue('NoRemove') -eq 1 -or $k.GetValue('ParentKeyName') -or "$($k.GetValue('ReleaseType'))" -match 'Update|Hotfix') { continue }
            # Windows Installer programs always go the same way, whatever their entry says.
            if ($k.GetValue('WindowsInstaller') -eq 1 -and $k.PSChildName -match '^\{[0-9A-Fa-f-]{36}\}$') { $cmd = "`"$env:SystemRoot\System32\msiexec.exe`" /x $($k.PSChildName) /passive /norestart" }
            if (-not $cmd) { continue }
            $maker = "$($k.GetValue('Publisher'))".Trim(); $kb = $k.GetValue('EstimatedSize'); $size = if ($kb -is [int] -and $kb -gt 0) { [long]$kb * 1KB } else { [long]0 }
            $note = (@($maker, "$($k.GetValue('DisplayVersion'))") | Where-Object { $_ }) -join ', '
            [pscustomobject]@{ Id = "program/$root\$($k.PSChildName)"; Level = $(if ($name -match $script:Helpers) { 'Needed by others' } else { 'Installed programs' }); Kind = 'program'; Name = $name; Targets = @($cmd); Note = $note; Size = $size
                Key = "$root\$($k.PSChildName)"; Maker = $maker; Folder = [Environment]::ExpandEnvironmentVariables("$($k.GetValue('InstallLocation'))").Trim('" ').Replace('/', '\').TrimEnd('\'); User = $own
                # Games from Steam or Epic and web apps are removed by the program they came from.
                Launcher = $cmd -match '://|--uninstall-app-id' }
        }
    }
}
# ---- Install programs: through winget, the installer that is part of Windows
# group|name|winget id|what it is|how it is called in the list of installed programs, if not by its name
$script:AppList = @(@'
Browsers|Firefox|Mozilla.Firefox|Private and open source|^Mozilla Firefox
Browsers|Google Chrome|Google.Chrome|The most used browser
Browsers|Brave|Brave.Brave|Blocks ads by itself
Browsers|Vivaldi|Vivaldi.Vivaldi|Lots of ways to make it yours
Browsers|LibreWolf|LibreWolf.LibreWolf|Firefox with stricter privacy
Browsers|Tor Browser|TorProject.TorBrowser|Hides where you are; slower
Chat and mail|Discord|Discord.Discord|Voice and chat for gamers
Chat and mail|Signal|OpenWhisperSystems.Signal|Private messages
Chat and mail|Telegram|Telegram.TelegramDesktop|Messages and channels
Chat and mail|Zoom|Zoom.Zoom|Video calls
Chat and mail|Slack|SlackTechnologies.Slack|Chat for work
Chat and mail|Thunderbird|Mozilla.Thunderbird|Free mail program|^Mozilla Thunderbird
Games|Steam|Valve.Steam|Game store and library|^Steam$
Games|Epic Games Launcher|EpicGames.EpicGamesLauncher|Free games every week
Games|GOG Galaxy|GOG.Galaxy|Games without copy protection
Games|EA app|ElectronicArts.EADesktop|Games from Electronic Arts
Games|Ubisoft Connect|Ubisoft.Connect|Games from Ubisoft
Games|Playnite|Playnite.Playnite|All your game stores in one library
Games|Heroic|HeroicGamesLauncher.HeroicGamesLauncher|Light launcher for Epic, GOG and Amazon
Games|Prism Launcher|PrismLauncher.PrismLauncher|Minecraft with mods
Games|MSI Afterburner|Guru3D.Afterburner|Shows FPS and tunes graphics cards
Music, video and pictures|VLC|VideoLAN.VLC|Plays every video and music file|^VLC media player
Music, video and pictures|MPC-HC|clsid2.mpc-hc|Small and fast video player
Music, video and pictures|foobar2000|PeterPawlowski.foobar2000|Light music player
Music, video and pictures|OBS Studio|OBSProject.OBSStudio|Records and streams your screen
Music, video and pictures|ShareX|ShareX.ShareX|Screenshots with many extras
Music, video and pictures|HandBrake|HandBrake.HandBrake|Makes videos smaller
Music, video and pictures|Kdenlive|KDE.Kdenlive|Video editing
Music, video and pictures|Audacity|Audacity.Audacity|Records and edits sound
Music, video and pictures|GIMP|GIMP.GIMP.3|Photo editing
Music, video and pictures|Krita|KDE.Krita|Drawing and painting
Music, video and pictures|Inkscape|Inkscape.Inkscape|Logos and vector drawings
Music, video and pictures|Paint.NET|dotPDN.PaintDotNet|Between Paint and Photoshop
Music, video and pictures|Blender|BlenderFoundation.Blender|3D models and animation
Music, video and pictures|IrfanView|IrfanSkiljan.IrfanView|Opens pictures very fast
Documents|LibreOffice|TheDocumentFoundation.LibreOffice|Free office programs
Documents|ONLYOFFICE|ONLYOFFICE.DesktopEditors|Free office that looks like Microsoft's
Documents|Adobe Acrobat Reader|Adobe.Acrobat.Reader.64-bit|Reads and signs PDF files|^Adobe Acrobat
Documents|SumatraPDF|SumatraPDF.SumatraPDF|Tiny PDF and book reader
Documents|Notepad++|Notepad++.Notepad++|Better text editor|^Notepad\+\+
Documents|Obsidian|Obsidian.Obsidian|Notes that link together
Documents|Joplin|Joplin.Joplin|Notes on all your devices
Documents|Notion|Notion.Notion|Notes and planning, online
Handy tools|7-Zip|7zip.7zip|Opens and makes ZIP, RAR and 7z files
Handy tools|Everything|voidtools.Everything|Finds any file at once
Handy tools|PowerToys|Microsoft.PowerToys|Extra tools from Microsoft|^PowerToys
Handy tools|Bitwarden|Bitwarden.Bitwarden|Remembers your passwords safely
Handy tools|KeePassXC|KeePassXCTeam.KeePassXC|Passwords in a file you keep
Handy tools|qBittorrent|qBittorrent.qBittorrent|Torrents without ads
Handy tools|LocalSend|LocalSend.LocalSend|Sends files to phones and PCs nearby
Handy tools|Google Drive|Google.GoogleDrive|Your Google files on this PC
Handy tools|Dropbox|Dropbox.Dropbox|Files on all your devices
Handy tools|Syncthing|Syncthing.Syncthing|Keeps folders the same without a cloud
Handy tools|TeamViewer|TeamViewer.TeamViewer|Help somebody on their PC
Handy tools|Malwarebytes|Malwarebytes.Malwarebytes|Second opinion on viruses
Handy tools|Rufus|Rufus.Rufus|Makes USB sticks that install Windows
Handy tools|CrystalDiskInfo|CrystalDewWorld.CrystalDiskInfo|Health of your drives
Handy tools|CPU-Z|CPUID.CPU-Z|Shows your processor and memory|CPU-Z
Handy tools|GPU-Z|TechPowerUp.GPU-Z|Shows your graphics card
Handy tools|HWiNFO|REALiX.HWiNFO|All temperatures and sensors
Handy tools|HWMonitor|CPUID.HWMonitor|Simple list of temperatures|HWMonitor
Handy tools|Fan Control|Rem0o.FanControl|Makes your fans quieter|^(Fan ?Control)
Handy tools|Twinkle Tray|xanderfrangos.twinkletray|Screen brightness from the taskbar
Handy tools|WinDirStat|WinDirStat.WinDirStat|Shows what fills a drive
Handy tools|Revo Uninstaller|RevoUninstaller.RevoUninstaller|Removes stubborn programs
Handy tools|AutoHotkey|AutoHotkey.AutoHotkey|Your own keyboard shortcuts
For developers|Visual Studio Code|Microsoft.VisualStudioCode|Code editor from Microsoft|^Microsoft Visual Studio Code
For developers|Git|Git.Git|Keeps track of code changes|^Git( version|$)
For developers|GitHub Desktop|GitHub.GitHubDesktop|Git with buttons
For developers|Python 3.13|Python.Python.3.13|Programming language|^Python 3\.13
For developers|Node.js|OpenJS.NodeJS.LTS|JavaScript outside the browser
For developers|Windows Terminal|Microsoft.WindowsTerminal|Modern command window|^Microsoft\.WindowsTerminal$
For developers|Docker Desktop|Docker.DockerDesktop|Runs containers
For developers|JetBrains Toolbox|JetBrains.Toolbox|Installs JetBrains editors
For developers|WinSCP|WinSCP.WinSCP|Copies files to servers
For developers|PuTTY|PuTTY.PuTTY|Connects to servers
For developers|Claude|Anthropic.Claude|AI assistant|^(Claude|AnthropicPBC\.Claude)$
Needed by games and programs|Visual C++ 2015 and later (64-bit)|Microsoft.VCRedist.2015+.x64|Fixes missing VCRUNTIME140.dll|^Microsoft Visual C\+\+ (v14|2015|2017|2019|2022).*x64
Needed by games and programs|Visual C++ 2015 and later (32-bit)|Microsoft.VCRedist.2015+.x86|Same, for older programs|^Microsoft Visual C\+\+ (v14|2015|2017|2019|2022).*x86
Needed by games and programs|DirectX for older games|Microsoft.DirectX|Fixes missing d3dx9 files|^DirectX
Needed by games and programs|.NET 8 desktop|Microsoft.DotNet.DesktopRuntime.8|Used by many programs|^Microsoft Windows Desktop Runtime - 8\.
Needed by games and programs|.NET 9 desktop|Microsoft.DotNet.DesktopRuntime.9|Used by many programs|^Microsoft Windows Desktop Runtime - 9\.
Needed by games and programs|.NET 10 desktop|Microsoft.DotNet.DesktopRuntime.10|Used by newer programs|^Microsoft Windows Desktop Runtime - 10\.
Needed by games and programs|Java 21|EclipseAdoptium.Temurin.21.JRE|Free version of Java|^Eclipse Temurin JRE.* 21
'@ -split "`r?`n" | ForEach-Object {
    $g, $n, $id, $note, $like = $_ -split '\|', 5
    [pscustomobject]@{ Id = "winget/$id"; Level = "Get $g"; Kind = 'winget'; Name = $n; Targets = @($id); Note = $note; Size = [long]0; Like = $(if ($like) { $like } else { '^' + [regex]::Escape($n) }) }
})
function Get-InstalledPrograms {
    foreach ($root in $script:UninstallKeys) { if ($script:SkipUserSettings -and $root -like 'HKCU:*') { continue }; foreach ($k in @(Get-ChildItem -LiteralPath $root -ErrorAction SilentlyContinue)) { $n = "$($k.GetValue('DisplayName'))".Trim(); if ($n) { $n } } }
    $script:Apps
}
function Test-InstalledApp($Item, $Names) { @(@($Names) -match $Item.Like).Count -gt 0 }
# Returns nothing when it worked, otherwise what went wrong.
function Install-Program($Winget, $Id, $Verb = 'install') {
    if ($Id -notmatch '^[\w.+-]+$') { throw 'Bad program id' }
    $p = Start-Process $Winget -ArgumentList "$Verb --exact --id $Id --source winget --silent --disable-interactivity --accept-package-agreements --accept-source-agreements" -WindowStyle Hidden -PassThru; $null = $p.Handle
    while (-not $p.HasExited) { if ($script:StopNow) { return 'you stopped waiting; it may still finish by itself' }; Step-Window; Start-Sleep -Milliseconds 150 }
    switch ($p.ExitCode) {
        { $_ -in 0, -1978335189, -1978335135, -1978334967 } { return }  # done, already newest, already there, done after a restart
        -1978335212 { return 'not offered for this PC right now' }
        -1978335215 { return 'the download did not match its checksum, so it was not installed' }
        -1978334966 { return 'restart this PC first, then try again' }
        default     { return "its installer stopped with code $_" }
    }
}
function Invoke-Install($Items) {
    $items = @($Items); if (-not $items.Count -or $script:Busy) { return }; $page = $script:Page; $new = $page -eq 'Updates'
    $w = Get-Command winget.exe -ErrorAction SilentlyContinue
    if (-not $w) { [void](Show-Ask 'App Installer is missing' 'Windows needs it to install programs. Get "App Installer" from the Microsoft Store, then try again.' 'OK'); return }
    if (-not (Show-Ask "$(if ($new) { 'Update' } else { 'Install' }) $(if ($items.Count -eq 1) { 'this' } else { "these $($items.Count) programs" })?" (@($items | ForEach-Object { if ($new) { "$($_.Name): $($_.Note)" } else { $_.Name } }) -join "`n") $(if ($new) { 'Update now' } else { 'Install now' }) 'Cancel' "Downloaded from their makers through winget, the installer in Windows. By continuing you accept the license terms of each program.$(if ($new) { ' Close these programs first.' })")) { return }
    $u = $script:UI; $ok = 0; $bad = @(); $n = 0; Set-Busy $true 'Starting...'
    try {
        foreach ($i in $items) {
            $u.Intro.Text = "$(if ($new) { 'Updating' } else { 'Installing' }) $($i.Name) ($($n + 1) of $($items.Count))"; $u.Progress.Value = 100 * $n++ / $items.Count
            $script:StopNow = $false; $u.Stop.Content = 'Stop waiting for this one'; $u.Stop.Visibility = 'Visible'; Step-Window -Now
            $why = try { Install-Program $w.Source $i.Targets[0] $(if ($new) { 'upgrade' } else { 'install' }) } catch { $_.Exception.Message }
            if ($why) { $bad += "$($i.Name): $why" } else { $ok++; if ($new) { $script:UpdateRows = @($script:UpdateRows | Where-Object Id -ne $i.Id) } }
        }
        if ($ok) { Add-History "$(if ($new) { 'Updated' } else { 'Installed' }): $(Format-Count $ok 'program')" $ok 0 }
        [void](Show-Ask "$(Format-Count $ok 'program') $(if ($new) { 'updated' } else { 'installed' })" ((@(if ($bad) { 'Needs a look:' }) + $bad) -join "`n") 'OK')
    } catch { [void](Show-Ask 'It stopped early' $_.Exception.Message 'OK') }
    finally { $script:CleanStale = $true; Set-Busy $false; Show-Page $page }
}
function Export-ProgramList($File, $Ids) { [pscustomobject]@{ App = 'WinUltimate'; Version = $script:Version; Programs = @($Ids) } | ConvertTo-Json | Out-File -LiteralPath $File -Encoding UTF8 }
# Only programs on this app's own list count, so a file from somebody else cannot bring in anything new.
function Import-ProgramList($File) {
    if ((Get-Item -LiteralPath $File).Length -gt 1MB) { throw 'This is not a program list from WinUltimate.' }
    $j = try { Get-Content -LiteralPath $File -Raw -Encoding UTF8 | ConvertFrom-Json } catch { }
    if ("$($j.App)" -ne 'WinUltimate' -or $null -eq $j.Programs) { throw 'This is not a program list from WinUltimate.' }
    $ids = @($j.Programs | Where-Object { $_ -is [string] } | Select-Object -Unique); $use = @($script:AppList | Where-Object { $_.Targets[0] -in $ids })
    [pscustomobject]@{ Ids = @($use | ForEach-Object Id); Unknown = $ids.Count - $use.Count }
}
function Save-ProgramList {
    $on = @($script:Rows | Where-Object On); $what = if ($on) { 'you selected' } else { 'that are installed here' }; if (-not $on) { $on = @($script:Rows | Where-Object Right) }
    if (-not $on) { [void](Show-Ask 'Nothing to save yet' 'Select some programs first.' 'OK'); return }
    $f = Select-File -Save 'programs'; if (-not $f) { return }
    try { Export-ProgramList $f @($on | ForEach-Object { $_.Item.Targets[0] }); [void](Show-Ask 'List saved' "$(Format-Count $on.Count 'program') $what, saved in $f. Open it on a new PC to install them all." 'OK') } catch { [void](Show-Ask 'That did not work' $_.Exception.Message 'OK') }
}
function Open-ProgramList {
    $f = Select-File -What 'programs'; if (-not $f) { return }
    try {
        $c = Import-ProgramList $f; Set-Ticks { param($r) $r.Item.Id -in $c.Ids -and -not $r.Right }
        $n = @($script:Rows | Where-Object On).Count
        [void](Show-Ask 'List opened' "$(Format-Count $n 'program') selected. $($c.Ids.Count - $n) are already installed.$(if ($c.Unknown) { " $($c.Unknown) are not known to this version." })" 'OK')
    } catch { [void](Show-Ask 'That file did not work' $_.Exception.Message 'OK') }
}
# ---- Store apps and drivers that can go
function Get-StoreApps {
    if ($script:SkipUserSettings) { return }
    if (-not $script:StoreNames) { $script:StoreNames = @{}; foreach ($a in @(Get-StartApps | Where-Object AppID -like '*!*')) { $k = ($a.AppID -split '!')[0]; if (-not $script:StoreNames[$k]) { $script:StoreNames[$k] = $a.Name } } }
    # Apps without a line in Start are parts of other apps, so they are left out.
    foreach ($p in @(Get-AppxPackage | Where-Object { -not $_.IsFramework -and -not $_.NonRemovable -and "$($_.SignatureKind)" -ne 'System' -and $_.Name -notmatch $script:ProtectedApps -and $script:StoreNames[$_.PackageFamilyName] } | Sort-Object { $script:StoreNames[$_.PackageFamilyName] })) {
        [pscustomobject]@{ Id = "storeapp/$($p.Name)"; Level = 'Store apps'; Kind = 'storeapp'; Name = $script:StoreNames[$p.PackageFamilyName]; Targets = @($p.Name); Note = "$($p.Name), $($p.Version)"; Size = [long]0 }
    }
}
$script:InfFolder = "$env:SystemRoot\INF"; $script:ClassKey = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class'
# Devices that are only unplugged still count as using their driver. Windows itself refuses to delete one that is in use.
function Get-UnusedDrivers {
    if (-not (Test-Admin) -and $script:InfFolder -like "$env:SystemRoot*") { return }
    $used = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase); $root = Get-Item -LiteralPath $script:ClassKey -ErrorAction SilentlyContinue; if (-not $root) { return }
    foreach ($c in $root.GetSubKeyNames()) {
        $k = try { $root.OpenSubKey($c) } catch { }; if (-not $k) { continue }
        foreach ($n in $k.GetSubKeyNames()) { if ($n -match '^\d{4}$') { try { $x = $k.OpenSubKey($n); $v = $x.GetValue('InfPath'); $x.Close(); if ($v) { [void]$used.Add("$v") } } catch { return } } }
        $k.Close()
    }
    if (-not $used.Count) { return }
    foreach ($f in [IO.Directory]::GetFiles($script:InfFolder, 'oem*.inf')) {
        $inf = [IO.Path]::GetFileName($f); if ($inf -notmatch '^oem\d+\.inf$' -or $used.Contains($inf)) { continue }
        $t = try { [IO.File]::ReadAllText($f) } catch { continue }
        $get = { param($n) $v = [regex]::Match($t, "(?im)^\s*$n\s*=\s*([^;\r\n]+)").Groups[1].Value.Trim().Trim('"'); if ($v -match '^%(.+)%$') { $v = [regex]::Match($t, "(?im)^\s*`"?$([regex]::Escape($Matches[1]))`"?\s*=\s*`"?([^`"\r\n;]+)").Groups[1].Value.Trim() }; $v }
        # Printers, add-on parts and firmware are used in ways that are not listed there.
        $class = & $get 'Class'; if ($class -notin 'Display', 'MEDIA', 'Net', 'System', 'USB', 'HIDClass', 'Bluetooth', 'Image', 'Camera', 'Ports', 'Modem', 'Monitor', 'Mouse', 'Keyboard') { continue }
        $kind = @{ MEDIA = 'sound'; Net = 'network'; System = 'mainboard'; HIDClass = 'input device'; Image = 'scanner'; Display = 'graphics' }[$class]; if (-not $kind) { $kind = $class }
        [pscustomobject]@{ Id = "driver/$inf"; Level = 'Unused drivers'; Kind = 'driver'; Name = "$(& $get 'Provider') $kind driver"; Targets = @($inf); Note = "Version $(((& $get 'DriverVer') -split ',')[-1].Trim()), $inf"; Size = [long]0 }
    }
}
function Remove-Driver($Inf) {
    if ($Inf -notmatch '^oem\d+\.inf$') { throw 'Bad driver name' }
    if (-not @(Get-UnusedDrivers | Where-Object { $_.Targets[0] -eq $Inf }).Count) { throw 'A device uses this driver now' }
    New-DataDir; $to = Join-Path $script:DataDir "drivers\$([IO.Path]::GetFileNameWithoutExtension($Inf)) $(Get-Date -Format 'yyyyMMdd-HHmmss-fff')"; [void](New-Item -ItemType Directory $to)
    $pnp = "$env:SystemRoot\System32\pnputil.exe"
    $c = Wait-Program $pnp "/export-driver $Inf `"$to`""; if ($c -or -not @([IO.Directory]::GetFiles($to, '*.inf', 'AllDirectories')).Count) { throw 'No copy could be saved, so the driver was left alone' }
    $c = Wait-Program $pnp "/delete-driver $Inf"; if ($c -notin 0, 3010) { throw "Windows kept it (code $c). It is probably still in use." }
}
# Starts a program without admin rights, as the signed-in user. Entries of one account can be written by any program, so they never get more.
function Start-AsUser($File, $Arguments) {
    if (-not (Test-Admin)) { [void]$(if ($Arguments) { Start-Process $File -ArgumentList $Arguments } else { Start-Process $File }); return }
    $name = 'WinUltimate uninstall ' + [guid]::NewGuid().ToString('N')
    $act = if ($Arguments) { New-ScheduledTaskAction -Execute "`"$File`"" -Argument $Arguments } else { New-ScheduledTaskAction -Execute "`"$File`"" }
    $who = New-ScheduledTaskPrincipal -UserId ([Security.Principal.WindowsIdentity]::GetCurrent().Name) -LogonType Interactive -RunLevel Limited
    $set = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
    [void](Register-ScheduledTask -TaskName $name -Action $act -Principal $who -Settings $set -Force)
    try {
        Start-ScheduledTask -TaskName $name; $end = (Get-Date).AddSeconds(10)
        # 267011 means it has not run yet.
        while ((Get-ScheduledTaskInfo -TaskName $name).LastTaskResult -eq 267011 -and (Get-Date) -lt $end) { Step-Window; Start-Sleep -Milliseconds 100 }
    } finally { Unregister-ScheduledTask -TaskName $name -Confirm:$false }
}
# Many uninstallers start a copy of themselves and stop, so follow every program they start. Returns gone, still or launcher.
function Invoke-Uninstall($App, [int]$Minutes = 30) {
    $file, $arg = Split-Command $App.Targets[0]; if (-not $file) { throw 'Its uninstall command cannot be read' }
    if (-not $App.Launcher -and (Test-Gone $file)) { throw 'Its uninstaller is missing. Clean up, Leftovers can remove the entry.' }
    $since = (Get-Date).AddSeconds(-1); $ids = New-Object 'System.Collections.Generic.HashSet[int]'
    if ($App.User -or $App.Launcher) { Start-AsUser $file $arg } else { $p = if ($arg) { Start-Process $file -ArgumentList $arg -PassThru } else { Start-Process $file -PassThru }; if ($p) { [void]$ids.Add($p.Id) } }
    if ($App.Launcher) { return 'launcher' }
    $end = (Get-Date).AddMinutes($Minutes); $idle = 0; $goneAt = $null
    while (-not $script:StopNow -and (Get-Date) -lt $end) {
        foreach ($x in 1..6) { Step-Window; Start-Sleep -Milliseconds 100 }
        $new = @(Get-CimInstance Win32_Process -Property ProcessId, ParentProcessId, Name, ExecutablePath, CommandLine, CreationDate | Where-Object { $_.CreationDate -ge $since })
        do { $n = $ids.Count; foreach ($x in $new) { if ($ids.Contains([int]$x.ParentProcessId) -or $x.ExecutablePath -eq $file -or "$($x.CommandLine)".IndexOf($file, [StringComparison]::OrdinalIgnoreCase) -ge 0 -or $x.Name -match '^(Au_|Un_[A-Z]|_iu\w+|_unins\w*)\.') { [void]$ids.Add([int]$x.ProcessId) } } } while ($ids.Count -gt $n)
        # A goodbye page in the browser does not count as still working.
        $busy = @($new | Where-Object { $ids.Contains([int]$_.ProcessId) -and $_.Name -notmatch '^(msedge|chrome|firefox|brave|opera|vivaldi|explorer|conhost)\.' }).Count
        if (-not $goneAt -and -not (Test-Path -LiteralPath $App.Key)) { $goneAt = Get-Date }
        $idle = if ($busy) { 0 } else { $idle + 1 }
        if ($idle -ge 4 -or ($goneAt -and ((Get-Date) - $goneAt).TotalSeconds -gt 60)) { break }
    }
    if (Test-Path -LiteralPath $App.Key) { 'still' } else { 'gone' }
}
# Only folders and keys named exactly like the program, and never one that another installed program uses.
function Get-LeftBehind($App, $Others) {
    $maker = "$($App.Maker)" -replace '(?i)[,.]|\b(inc|llc|ltd|limited|corp|corporation|gmbh|co|sa|sl|ab|bv|software|the)\b', '' -replace '\s+', ' '
    $clean = "$($App.Name)" -replace '\s*\([^)]*\)', '' -replace '(?i)\s+(version\s+)?v?\d+(\.\d+)+.*$', '' -replace '(?i)\s+(x64|x86|64-bit|32-bit)\b.*$', ''
    $names = @(Get-PlainName $clean); $mk = Get-PlainName $maker
    if ($mk.Length -ge 3 -and $names[0].StartsWith($mk) -and $names[0].Length -gt $mk.Length + 2) { $short = $names[0].Substring($mk.Length) } else { $short = $null }
    $good = { param($n) $n.Length -ge 3 -and $n -notin $script:SharedNames }
    $names = @($names | Where-Object { & $good $_ })
    $inside = @($names) + @($short) | Where-Object { $_ -and $_.Length -ge 3 -and $_ -notin 'app', 'update', 'updater', 'common', 'launcher', 'installer' }
    $used = @(foreach ($o in $Others) { $o.Folder; if (-not $o.Launcher) { (Split-Command $o.Targets[0])[0] } }) | Where-Object { $_ -match '^[A-Za-z]:\\' }
    $places = @($env:ProgramFiles, ${env:ProgramFiles(x86)}, $env:ProgramData); if (-not $script:SkipUserSettings) { $places += $env:LOCALAPPDATA, "$env:LOCALAPPDATA\Programs", $env:APPDATA, "$env:USERPROFILE\AppData\LocalLow" }
    if ($script:LeftPlaces) { $places = $script:LeftPlaces }
    $dirs = @()
    if ($App.Folder -match '^[A-Za-z]:\\[^\\]+' -and (Get-PlainName (Split-Path $App.Folder -Leaf)) -in (@($names) + @($inside | Where-Object { & $good $_ }))) { $dirs += $App.Folder }
    foreach ($p in $places | Where-Object { $_ -and [IO.Directory]::Exists($_) }) {
        foreach ($d in [IO.Directory]::GetDirectories($p)) {
            $n = Get-PlainName (Split-Path $d -Leaf)
            if ($n -in $names) { $dirs += $d }
            elseif ($mk.Length -ge 3 -and $n -eq $mk) { try { foreach ($x in [IO.Directory]::GetDirectories($d)) { if ((Get-PlainName (Split-Path $x -Leaf)) -in $inside) { $dirs += $x } } } catch { } }
        }
    }
    foreach ($d in $dirs | Select-Object -Unique) {
        if (-not [IO.Directory]::Exists($d) -or -not (Test-LeftFolder $d) -or @($used | Where-Object { "$_\".StartsWith("$d\", [StringComparison]::OrdinalIgnoreCase) }).Count) { continue }
        $size = [long](Get-OwnFiles $d 0 5 | Measure-Object Length -Sum).Sum
        [pscustomobject]@{ Id = "left/$d"; Level = 'Left behind'; Kind = 'leftdir'; Name = $d; Targets = @($d); Note = "Left by $clean. Can hold your settings, saves or projects."; Size = $size }
    }
    $roots = @('HKLM:\SOFTWARE', 'HKLM:\SOFTWARE\WOW6432Node'); if (-not $script:SkipUserSettings) { $roots += 'HKCU:\Software' }
    if ($script:LeftRoots) { $roots = $script:LeftRoots }
    foreach ($root in $roots) {
        foreach ($k in @(Get-ChildItem -LiteralPath $root -ErrorAction SilentlyContinue)) {
            $n = Get-PlainName $k.PSChildName
            $hit = if ($n -in $names) { "$root\$($k.PSChildName)" } elseif ($mk.Length -ge 3 -and $n -eq $mk) { Get-ChildItem -LiteralPath "$root\$($k.PSChildName)" -ErrorAction SilentlyContinue | Where-Object { (Get-PlainName $_.PSChildName) -in $inside } | ForEach-Object { "$root\$($k.PSChildName)\$($_.PSChildName)" } }
            foreach ($h in $hit) { [pscustomobject]@{ Id = "left/$h"; Level = 'Left behind'; Kind = 'leftkey'; Name = "Registry: $($h -replace ':', '')"; Targets = @("key|$h|"); Note = "Settings of $clean. A backup is saved first."; Size = [long]0 } }
        }
    }
}
# A real folder at least two levels deep that is not one of Windows' own places.
function Test-LeftFolder($Path) {
    $p = $Path.TrimEnd('\')
    $never = @($env:SystemRoot, $env:ProgramFiles, ${env:ProgramFiles(x86)}, $env:ProgramData, $env:USERPROFILE, (Split-Path $env:USERPROFILE), $env:LOCALAPPDATA, $env:APPDATA, $script:DataDir, (Get-DownloadsFolder)) + @('Desktop', 'MyDocuments', 'MyPictures', 'MyVideos', 'MyMusic' | ForEach-Object { [Environment]::GetFolderPath($_) })
    foreach ($n in $never) { if ($n -and "$n\".StartsWith("$p\", [StringComparison]::OrdinalIgnoreCase)) { return $false } }
    $p -match '^[A-Za-z]:\\[^\\]+' -and -not "$p\".StartsWith("$env:SystemRoot\", [StringComparison]::OrdinalIgnoreCase) -and -not (Test-Kept $p) -and (Test-SafeFolder $p)
}
# Windows deletes for good, without asking, when the Recycle Bin is off or too small. This finds out first.
function Test-BinFits($Path, [long]$Size) {
    foreach ($h in 'HKCU:', 'HKLM:') { if ((Get-RegValue "$h\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer" 'NoRecycleFiles') -eq 1) { return $false } }
    $id = try { [regex]::Match("$((Get-Volume -DriveLetter $Path.Substring(0, 1) -ErrorAction Stop).UniqueId)", '\{[0-9a-fA-F-]+\}').Value } catch { }
    if (-not $id) { return $false }
    $k = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\BitBucket\Volume\$id"
    if ((Get-RegValue $k 'NukeOnDelete') -eq 1) { return $false }
    # Without a number Windows picks a size itself, at least 5 percent of the drive.
    $max = Get-RegValue $k 'MaxCapacity'; $room = if ($max -is [int]) { [long]$max * 1MB } else { [long]((New-Object IO.DriveInfo $Path.Substring(0, 1)).TotalSize * 0.05) }
    $Size -lt $room
}
function Move-ToBin($Path) {
    $size = if ([IO.File]::Exists($Path)) { (New-Object IO.FileInfo $Path).Length } else { [long](Get-OwnFiles $Path 0 60 | Measure-Object Length -Sum).Sum; if ($script:FilesCut) { throw 'Too many files to check. Delete it yourself in File Explorer.' } }
    if (-not (Test-BinFits $Path $size)) { throw 'Your Recycle Bin is off or too small for this, so nothing was deleted.' }
    Add-Type -AssemblyName Microsoft.VisualBasic
    if ([IO.File]::Exists($Path)) { [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($Path, 'OnlyErrorDialogs', 'SendToRecycleBin'); return }
    [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteDirectory($Path, 'OnlyErrorDialogs', 'SendToRecycleBin')
}
function Remove-LeftBehind($Item) {
    if ($Item.Kind -eq 'leftkey') { Remove-Leftover $Item.Targets[0]; return }
    if ($Item.Kind -eq 'driver') { Remove-Driver $Item.Targets[0]; return }
    if ($Item.Kind -eq 'storeapp') { if ($Item.Targets[0] -match $script:ProtectedApps) { throw 'Windows needs this app' }; Remove-StoreApp $Item.Targets[0]; if (Get-AppxPackage -Name $Item.Targets[0]) { throw 'Windows kept it' }; return }
    if (-not (Test-LeftFolder $Item.Targets[0])) { throw 'This folder is protected' }
    Move-ToBin $Item.Targets[0]
}

# ---- Clean up: tools
# Runs a program while the window stays alive. Returns its exit code.
function Wait-Program($File, $Arguments) {
    $p = Start-Process $File -ArgumentList $Arguments -WindowStyle Hidden -PassThru
    $null = $p.Handle
    while (-not $p.HasExited) { Step-Window; Start-Sleep -Milliseconds 150 }
    $p.ExitCode
}
function Show-TextFile($Name, $Lines) {
    New-DataDir
    $file = Join-Path $script:DataDir $Name
    if ($script:Lang -ne 'en') { $Lines = @($Lines | ForEach-Object { Tr $_ }) }
    $Lines | Out-File -LiteralPath $file -Encoding UTF8 -Width 250
    # Through Explorer, so the text editor does not get admin rights.
    if ($script:Form) { Start-Process explorer.exe "`"$file`"" }
}
# People move this folder to another drive, so ask Windows where it is.
function Get-DownloadsFolder {
    $d = Get-RegValue 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders' '{374DE290-123F-4565-9164-39C4925E467B}'
    if ($d) { [Environment]::ExpandEnvironmentVariables($d) } else { "$env:USERPROFILE\Downloads" }
}
# Every real file below the folders, skipping links and files that only exist in the cloud.
function Get-OwnFiles($Folders, [long]$MinSize, [int]$Seconds) {
    $end = (Get-Date).AddSeconds($Seconds); $script:FilesCut = $false
    $todo = New-Object 'System.Collections.Generic.Stack[IO.DirectoryInfo]'
    foreach ($f in $Folders | Where-Object { $_ -and (Test-Path -LiteralPath $_) }) { $todo.Push((New-Object IO.DirectoryInfo $f)) }
    while ($todo.Count) {
        if ((Get-Date) -gt $end) { $script:FilesCut = $true; return }
        Step-Window
        $d = $todo.Pop()
        try { $files = $d.GetFiles(); $subs = $d.GetDirectories() } catch { continue }
        foreach ($x in $files) { if ($x.Length -ge $MinSize -and -not ([int]$x.Attributes -band 0x441400)) { $x } }
        foreach ($s in $subs) { if (-not ($s.Attributes -band [IO.FileAttributes]::ReparsePoint)) { $todo.Push($s) } }
    }
}
# ---- What makes this PC less smooth than it could be
function Get-SmoothFacts {
    Add-Native; $ask = { param($c) try { @(& $c) } catch { @() } }
    $os = Get-CimInstance Win32_OperatingSystem -Property LastBootUpTime, TotalVisibleMemorySize, FreePhysicalMemory
    $system = & $ask { Get-Partition -DriveLetter $env:SystemDrive[0] -ErrorAction Stop | Get-Disk -ErrorAction Stop | Get-PhysicalDisk -ErrorAction Stop }
    Step-Window
    @{
        Laptop = $script:PC.Laptop; Up = ((Get-Date) - $os.LastBootUpTime).TotalDays; Memory = [long]$os.TotalVisibleMemorySize * 1KB; Free = [long]$os.FreePhysicalMemory * 1KB
        Screens = & $ask { [WinUlt.Screen]::All() }
        Cards = & $ask { Get-CimInstance Win32_VideoController -Property Name, DriverDate, ConfigManagerErrorCode }
        Sticks = & $ask { Get-CimInstance Win32_PhysicalMemory -Property Capacity, Speed, ConfiguredClockSpeed, SMBIOSMemoryType, FormFactor }
        Drives = & $ask { [IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -eq 'Fixed' -and $_.IsReady } | ForEach-Object { [pscustomobject]@{ Name = $_.Name.TrimEnd('\'); Size = $_.TotalSize; Free = $_.AvailableFreeSpace } } }
        Disks = & $ask { Get-PhysicalDisk | ForEach-Object { [pscustomobject]@{ Name = $_.FriendlyName; Health = "$($_.HealthStatus)" } } }
        SystemDisk = "$(@($system)[0].MediaType)"; TrimOff = (Get-RegValue 'HKLM:\SYSTEM\CurrentControlSet\Control\FileSystem' 'DisableDeleteNotification') -eq 1
        Devices = & $ask { Get-CimInstance Win32_PnPEntity -Property Name, ConfigManagerErrorCode | Where-Object { $_.ConfigManagerErrorCode -notin 0, 22, 45 } | ForEach-Object Name }
        Saver = (Get-PowerPlan) -eq 'a1841308-3541-4fab-bc81-f71556f20b4a'
    }
}
function Get-SmoothReport($F) {
    $look = @(); $good = @()
    foreach ($s in $F.Screens) {
        $at = "$($s.Width) x $($s.Height)"
        # Windows also calls 59.94 both 59 and 60, so small gaps mean nothing.
        if ($s.Best - $s.Hz -ge 5) { $look += "Your screen ($at) runs at $($s.Hz) Hz, but $($s.Best) Hz is possible.", '    Settings > System > Display > Advanced display > Choose a refresh rate.' } else { $good += "Screen: $at at $($s.Hz) Hz, the best at this size" }
        $big = @($F.Cards | Where-Object { $_.Name -match 'NVIDIA|Radeon (RX|Pro)|Intel.*Arc.*[AB]\d{3}' })
        if (-not $F.Laptop -and $big.Count -and $s.Card -notmatch 'NVIDIA|Radeon (RX|Pro)|Arc' -and $s.Card -match 'Radeon|Intel') { $look += "A screen is plugged into the slower built-in graphics ($($s.Card)).", "    Move its cable to the ports of your $($big[0].Name)." }
    }
    foreach ($c in $F.Cards) {
        if ($c.Name -match 'Microsoft Basic') { $look += 'Windows uses a basic driver for your graphics card, so games and video run badly.', '    Install the driver from NVIDIA, AMD or Intel.'; continue }
        if ($c.ConfigManagerErrorCode -eq 22 -or -not $c.DriverDate -or $c.Name -notmatch 'NVIDIA|AMD|Radeon|Intel') { continue }
        $age = ((Get-Date) - $c.DriverDate).TotalDays; $on = $c.DriverDate.ToString('yyyy-MM-dd')
        if ($age -gt 365) { $look += "The driver of your $($c.Name) is from $on.", '    A newer one can make games faster. Get it from NVIDIA, AMD or Intel.' } else { $good += "Graphics driver: $($c.Name), from $on" }
    }
    # Memory that is soldered in (types 27 to 30 and 35) cannot be changed.
    $m = @($F.Sticks | Where-Object { $_ -and $_.SMBIOSMemoryType -notin 27, 28, 29, 30, 35 }); $gb = [math]::Round($F.Memory / 1GB)
    if ($m.Count -eq 1) { $look += 'You have one memory stick. Two equal ones work faster, above all with built-in graphics.' }
    $slow = @($m | Where-Object { $_.Speed -gt 0 -and $_.ConfiguredClockSpeed -gt 0 -and $_.ConfiguredClockSpeed -lt $_.Speed * 0.9 })
    if ($slow) { $look += "Your memory runs at $($slow[0].ConfiguredClockSpeed), but is made for $($slow[0].Speed).", '    This can be normal with four sticks. Otherwise look for XMP or EXPO in your BIOS.' } elseif ($m.Count -gt 1) { $good += "Memory speed: $($m[0].ConfiguredClockSpeed)" }
    if ($gb -lt 8) { $look += "This PC has $gb GB of memory. Windows and games work better with 16 GB." }
    if ($F.Free -lt $F.Memory * 0.15) { $look += "Memory is nearly full now: $(Format-Size $F.Free) of $gb GB is free.", '    Close programs you do not use, browsers first.' } else { $good += "Memory: $(Format-Size $F.Free) of $gb GB is free now" }
    foreach ($d in $F.Drives) { if ($d.Free -lt $d.Size * 0.1) { $look += "Drive $($d.Name) is nearly full: $(Format-Size $d.Free) free.", '    See Clean up and Disk space in this app.' } else { $good += "Drive $($d.Name) has $(Format-Size $d.Free) free" } }
    foreach ($d in $F.Disks) { if ($d.Health -notin 'Healthy', 'Unknown', '') { $look += "Windows reports a problem with the drive $($d.Name): $($d.Health).", '    Copy your important files to another drive soon.' } }
    if ($F.SystemDisk -eq 'HDD') { $look += 'Windows is on a hard disk. An SSD is the biggest improvement you can make.' }
    if ($F.TrimOff) { $look += 'TRIM is off, which can slow an SSD down over time.', '    To turn it on, run as admin: fsutil behavior set DisableDeleteNotify 0' }
    if ($F.Saver) { $look += 'The power saver plan is on, which slows this PC down.' }
    if ($F.Up -gt 14) { $look += "Windows has been running for $([int]$F.Up) days. A restart can help." }
    foreach ($d in $F.Devices | Where-Object { $_ } | Select-Object -First 10) { $look += "This device has a problem: $d.", '    See Device Manager.' }
    "WinUltimate smoothness check, $(Get-Date -Format 'yyyy-MM-dd HH:mm'). Nothing was changed.", ''
    if ($look) { 'WORTH A LOOK'; $look | ForEach-Object { "  $_" } } else { 'Nothing was found that holds this PC back.' }
    if ($good) { '', 'LOOKS GOOD'; $good | ForEach-Object { "  $_" } }
}
# ---- Windows measures every start itself and writes down what was slower than usual.
function Get-BootEvents {
    Get-WinEvent -FilterHashtable @{ LogName = 'Microsoft-Windows-Diagnostics-Performance/Operational'; Id = 100, 101, 102, 103, 109; StartTime = (Get-Date).AddDays(-60) } -MaxEvents 400 -ErrorAction Stop | ForEach-Object {
        $h = @{}; foreach ($d in ([xml]$_.ToXml()).Event.EventData.Data) { $h[$d.Name] = $d.'#text' }; [pscustomobject]@{ Id = $_.Id; Time = $_.TimeCreated; Data = $h }
    }
}
function Test-BootLog { try { (Get-WinEvent -ListLog 'Microsoft-Windows-Diagnostics-Performance/Operational' -ErrorAction Stop).IsEnabled } catch { $true } }
function Get-StartupReport {
    $sec = { param($ms) '{0:N1} s' -f ([double]$ms / 1000) }
    "WinUltimate startup report, $(Get-Date -Format 'yyyy-MM-dd HH:mm'). Nothing was changed.", ''
    $post = Get-RegValue 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power' 'FwPOSTTime'
    if ($post -is [int] -and $post -gt 0) { "Before Windows: $(& $sec $post). That is your PC's own BIOS, not Windows.", '' }
    $why = ''; $ev = try { @(Get-BootEvents) } catch { if ("$($_.FullyQualifiedErrorId)" -notlike 'NoMatchingEventsFound*') { $why = $_.Exception.Message.Trim() }; @() }
    $boots = @($ev | Where-Object { $_.Id -eq 100 -and $_.Data.BootTime -as [long] } | Sort-Object Time -Descending)
    'LAST STARTS, until Windows was calm again'
    if ($boots) { $boots | Select-Object -First 8 | ForEach-Object { "  $($_.Time.ToString('yyyy-MM-dd HH:mm'))  $(& $sec $_.Data.BootTime), desktop after $(& $sec $_.Data.MainPathBootTime)" } }
    elseif ($why) { "  Windows would not show its log: $why" } elseif (-not (Test-BootLog)) { '  Windows does not keep this log on this PC. It was turned off.' } else { '  Windows has not written any down in the last 60 days.' }
    '', 'WHAT WINDOWS CALLED SLOWER THAN USUAL'
    $kind = @{ 101 = 'program'; 102 = 'driver'; 103 = 'service'; 109 = 'device' }
    $slow = @($ev | Where-Object { $_.Id -ne 100 -and $_.Data.DegradationTime -as [long] } | Group-Object { "$($_.Id)|$($_.Data.Name)" } | ForEach-Object {
        $x = $_.Group[0]; $n = if ("$($x.Data.FriendlyName)".Trim()) { "$($x.Data.FriendlyName)".Trim() } else { "$($x.Data.Name)" }
        [pscustomobject]@{ Text = "$n ($($kind[[int]$x.Id]))"; Times = $_.Count; Extra = ($_.Group | ForEach-Object { [long]$_.Data.DegradationTime } | Measure-Object -Average).Average } } | Sort-Object { $_.Times * $_.Extra } -Descending)
    if ($slow) { $slow | Select-Object -First 15 | ForEach-Object { "  $($_.Text): $(& $sec $_.Extra) extra, $(Format-Count $_.Times 'time')" } } else { '  Nothing.' }
    '', 'STARTS WITH WINDOWS NOW'
    $s = @(Get-StartupEntries | Where-Object On | ForEach-Object { "  $($_.Name)" }) + @($script:Catalog | Where-Object { $_.Kind -eq 'bgsvc' -and @(Get-Pending $_).Count } | ForEach-Object { "  $($_.Name) (service)" }); if ($s) { $s } else { '  No programs of your own.' }
    '', 'To start faster: turn programs off under Clean up, Starts with Windows. For services see Remove and tweak, Programs working in the background.'
}
# ---- Drive and battery health
function Get-DriveHealth {
    $disks = @(Read-Part 'drive health' { Get-PhysicalDisk | ForEach-Object {
        $c = try { $_ | Get-StorageReliabilityCounter -ErrorAction Stop } catch { }
        [pscustomobject]@{ Name = "$($_.FriendlyName)".Trim(); Type = "$($_.MediaType)"; Size = [long]$_.Size; Health = "$($_.HealthStatus)"; Wear = $c.Wear; Heat = $c.Temperature; Limit = $c.TemperatureMax; Hours = $c.PowerOnHours; Errors = [long]$c.ReadErrorsUncorrected + [long]$c.WriteErrorsUncorrected; Known = [bool]$c }
    } })
    $full = @{}; $turns = @{}
    foreach ($x in @(Get-CimInstance -Namespace root/wmi -ClassName BatteryFullChargedCapacity -ErrorAction SilentlyContinue | Where-Object { $_ })) { $full[$x.InstanceName] = $x.FullChargedCapacity }
    foreach ($x in @(Get-CimInstance -Namespace root/wmi -ClassName BatteryCycleCount -ErrorAction SilentlyContinue | Where-Object { $_ })) { $turns[$x.InstanceName] = $x.CycleCount }
    # Only the old way of asking gives the capacity a battery had when it was new.
    $bat = @(if ($full.Count) { try { Get-WmiObject -Namespace root\wmi -Class BatteryStaticData -ErrorAction Stop | ForEach-Object { [pscustomobject]@{ Name = "$($_.DeviceName)".Trim(); New = [long]$_.DesignedCapacity; Now = [long]$full[$_.InstanceName]; Turns = [int]$turns[$_.InstanceName] } } } catch { } })
    @{ Disks = $disks; Batteries = $bat }
}
function Get-DriveLines($H) {
    foreach ($d in $H.Disks) {
        $bad = @(); if ($d.Health -and $d.Health -ne 'Healthy') { $bad += "Windows reports: $($d.Health). Save your files somewhere else now" }
        if ($null -ne $d.Wear -and $d.Wear -ge 90) { $bad += 'nearly worn out. Plan to replace it' }
        if ($d.Errors) { $bad += "$($d.Errors) errors it could not repair. Save your files somewhere else" }
        if ($d.Heat -ge 70) { $bad += 'very hot. Check the airflow in your case' }
        "  $(if ($bad) { '!' } else { ' ' }) $($d.Name)$(if ($d.Type -and $d.Type -ne 'Unspecified') { ", $($d.Type)" }), $(Format-Size $d.Size): $(if ($bad) { $bad -join '; ' } elseif ($d.Health) { 'fine' } else { 'no answer' })"
        $more = @(if ($null -ne $d.Wear -and $d.Type -ne 'HDD') { if ($d.Wear -le 0) { 'no wear reported' } else { "$([Math]::Max(0, 100 - $d.Wear))% of its life left" } }; if ($d.Heat) { "$($d.Heat) degrees C" }; if ($d.Hours) { "on for $('{0:N0}' -f $d.Hours) hours ($('{0:N0}' -f ($d.Hours / 24)) days)" })
        if ($more) { "      $($more -join ', ')" } elseif (-not $d.Known) { '      This drive does not share its wear and temperature.' }
    }
    foreach ($b in $H.Batteries) {
        if ($b.New -le 0 -or $b.Now -le 0) { "    Battery $($b.Name): does not say how much it still holds"; continue }
        $left = [Math]::Min(100, [Math]::Round(100 * $b.Now / $b.New)); $word = if ($left -ge 80) { 'fine' } elseif ($left -ge 60) { 'getting old' } else { 'worn. A new battery helps a lot' }
        "  $(if ($left -lt 60) { '!' } else { ' ' }) Battery $($b.Name): holds $left% of what it did when new, $word$(if ($b.Turns) { ". Charged about $(Format-Count $b.Turns 'time')" })"
    }
}
function Get-DriveReport($H) {
    "Drive and battery health, $(Get-Date -Format 'yyyy-MM-dd HH:mm'). Nothing was changed.", ''
    $l = @(Get-DriveLines $H); if ($l) { $l } else { '  Windows gave no answer about the drives.' }
    '', 'A drive can still break without a warning. Keep a copy of files you cannot lose.'
    if (-not $H.Batteries.Count) { 'No battery was found, which is normal for a desktop PC.' }
}
function Get-HealthReport {
    "WinUltimate health report, $(Get-Date -Format 'yyyy-MM-dd HH:mm')"
    $os = Get-CimInstance Win32_OperatingSystem
    '', "$($os.Caption) build $($os.BuildNumber), last started $($os.LastBootUpTime)"
    "Restart needed to finish updates: $(if (Test-RestartNeeded) { 'yes' } else { 'no' })"
    '', 'DRIVES'
    Get-DriveLines (Get-DriveHealth)
    Get-Volume | Where-Object { $_.DriveLetter -and $_.DriveType -eq 'Fixed' } | ForEach-Object { "  $($_.DriveLetter): $(Format-Size $_.SizeRemaining) free of $(Format-Size $_.Size)" }
    '', 'PROGRAMS THAT START WITH WINDOWS'
    $s = @(Get-StartupEntries | Where-Object On); if ($s) { $s | ForEach-Object { "  $($_.Name): $($_.Command)" } } else { '  none in the registry' }
    '', 'CRASHES IN THE LAST 30 DAYS'
    $ev = @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; Id = 41, 1001, 6008; StartTime = (Get-Date).AddDays(-30) } -MaxEvents 20 -ErrorAction SilentlyContinue | Where-Object ProviderName -in 'Microsoft-Windows-Kernel-Power', 'Microsoft-Windows-WER-SystemErrorReporting', 'EventLog')
    if ($ev) { $ev | ForEach-Object { "  $($_.TimeCreated)  $(("$($_.Message)" -split "`r?`n")[0])" } } else { '  none found' }
    '', 'BIGGEST FILES IN YOUR FOLDERS AND ON OTHER DRIVES'
    $places = @($env:USERPROFILE) + @(Get-Volume | Where-Object { $_.DriveLetter -and $_.DriveType -eq 'Fixed' -and "$($_.DriveLetter):" -ne $env:SystemDrive } | ForEach-Object { "$($_.DriveLetter):\" })
    Get-OwnFiles $places 200MB 60 | Sort-Object Length -Descending | Select-Object -First 40 | ForEach-Object { '  {0,9}  {1}' -f (Format-Size $_.Length), $_.FullName }
    if ($script:FilesCut) { '  Stopped after a minute, so this list is not complete.' }
}
function Get-DuplicateReport($Folders) {
    'Duplicate files. Nothing was deleted. Check before you delete a copy yourself.', ''
    $total = [long]0
    $same = Get-OwnFiles $Folders 1MB 60 | Sort-Object FullName -Unique | Group-Object Length | Where-Object Count -gt 1
    foreach ($s in $same) {
        Step-Window
        $s.Group | ForEach-Object { $h = Get-FileHash -LiteralPath $_.FullName -ErrorAction SilentlyContinue; if ($h) { [pscustomobject]@{ Hash = $h.Hash; File = $_ } } } | Group-Object Hash | Where-Object Count -gt 1 | ForEach-Object {
            $size = $_.Group[0].File.Length; $total += $size * ($_.Count - 1)
            "$(Format-Size $size) each:"; $_.Group | ForEach-Object { "    $($_.File.FullName)" }; ''
        }
    }
    "Space used by extra copies: $(Format-Size $total)"
    if ($script:FilesCut) { 'Stopped after a minute, so this list is not complete.' }
}
# The current settings are saved first. netsh can read that file again.
function Repair-Internet {
    New-DataDir; $net = "$env:SystemRoot\System32\netsh.exe"
    $file = Join-Path $script:DataDir ('network-{0:yyyyMMdd-HHmmss}.txt' -f (Get-Date))
    [void](Wait-Program "$env:SystemRoot\System32\cmd.exe" "/d /c `"`"$net`" interface dump > `"$file`"`"")
    if (-not (Test-Path -LiteralPath $file) -or (Get-Item -LiteralPath $file).Length -lt 100) { throw 'No backup of your network settings could be made, so nothing was changed.' }
    Clear-DnsClientCache
    $c = Wait-Program $net 'winsock reset'; if ($c) { throw "The network reset stopped with code $c" }
    # Windows answers 1 here when it keeps one protected value. The rest is reset.
    foreach ($a in 'interface ipv4 reset', 'interface ipv6 reset') { $c = Wait-Program $net $a; if ($c -notin 0, 1) { throw "The network reset stopped with code $c" } }
    "Network settings: reset. Restart your PC now to finish.", "Your old settings are in $file. To put them back, run as admin: netsh -f `"$file`""
}
$script:UpdateFolders = "$env:SystemRoot\SoftwareDistribution", "$env:SystemRoot\System32\catroot2"
function Test-RestartNeeded { (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') -or (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired') }
function Get-RunningServices($Names) { foreach ($n in $Names) { $s = Get-Service $n -ErrorAction SilentlyContinue; if ($s) { @($s.DependentServices) + $s | Where-Object Status -eq 'Running' | ForEach-Object Name } } }
function Stop-ServiceNow($Name) {
    Stop-Service -Name $Name -Force -NoWait -ErrorAction SilentlyContinue -WarningAction SilentlyContinue
    $end = (Get-Date).AddSeconds(30); while ((Get-Service $Name).Status -ne 'Stopped' -and (Get-Date) -lt $end) { Step-Window; Start-Sleep -Milliseconds 150 }
}
# Moves the download folders of Windows Update aside. Windows makes new ones.
function Repair-WindowsUpdate {
    if ((Get-ServiceStart 'wuauserv') -eq 'disabled') { throw 'The Windows Update service is turned off, probably by another tool. Turn it on there first.' }
    if (Test-RestartNeeded) { throw 'Windows is waiting for a restart to finish an update. Restart first, then try again.' }
    $ran = @(Get-RunningServices 'UsoSvc', 'wuauserv', 'BITS', 'DoSvc', 'CryptSvc' | Select-Object -Unique); $bad = @(); $moved = 0
    try {
        foreach ($f in $script:UpdateFolders) {
            if (-not (Test-Path -LiteralPath $f)) { continue }
            $old = "$f.WinUltimate-old"; $ok = $false
            if (Test-Path -LiteralPath $old) { Remove-Item -LiteralPath $old -Recurse -Force }
            # Windows can start a service again in between, so try a few times.
            foreach ($try in 1..4) { foreach ($n in $ran) { Stop-ServiceNow $n }; try { [IO.Directory]::Move($f, $old); $ok = $true; $moved++; break } catch { Start-Sleep -Milliseconds 500 } }
            if (-not $ok) { $bad += Split-Path $f -Leaf }
        }
    } finally { foreach ($n in $ran) { Start-Service -Name $n -ErrorAction SilentlyContinue -WarningAction SilentlyContinue } }
    if (-not $moved) { throw 'Windows is still using its update files. Restart and try again.' }
    'Windows Update: reset. Open Windows Update and select Check for updates.'
    if ($bad) { "Windows kept using $($bad -join ', '). If updates still fail, restart and run this again." }
}
function Repair-Icons {
    Add-Native; $session = (Get-Process -Id $PID).SessionId
    $files = @(Get-ChildItem -LiteralPath "$env:LOCALAPPDATA\Microsoft\Windows\Explorer" -Force -File -ErrorAction SilentlyContinue | Where-Object Name -match '^(iconcache|thumbcache).*\.db$' | ForEach-Object FullName)
    if (Test-Path -LiteralPath "$env:LOCALAPPDATA\IconCache.db") { $files += "$env:LOCALAPPDATA\IconCache.db" }
    $shell = @(Get-Process explorer -ErrorAction SilentlyContinue | Where-Object SessionId -eq $session | ForEach-Object Id)
    $job = [WinUlt.IconRepair]::Start([int[]]$shell, [string[]]$files)
    while (-not $job.Done) { Step-Window; Start-Sleep -Milliseconds 50 }
    # Windows normally brings the taskbar back itself. Make sure it does.
    $end = (Get-Date).AddSeconds(8); while (-not (Get-Process explorer -ErrorAction SilentlyContinue | Where-Object SessionId -eq $session) -and (Get-Date) -lt $end) { Step-Window; Start-Sleep -Milliseconds 200 }
    if (-not (Get-Process explorer -ErrorAction SilentlyContinue | Where-Object SessionId -eq $session)) { Start-AsUser "$env:SystemRoot\explorer.exe" }
    if ($job.Error) { throw $job.Error }
    "Icons: $($job.Deleted) picture caches removed. Windows makes them again."; if ($job.Kept) { "$($job.Kept) were in use. Restart and run this again if icons are still wrong." }
}
function Reset-Store {
    if (-not (Get-AppxPackage Microsoft.WindowsStore)) { throw 'The Microsoft Store is not on this PC. You can get it under Add back.' }
    Start-AsUser "$env:SystemRoot\System32\wsreset.exe"; 'The Store is being reset. It opens by itself when it is ready.'
}
# ---- DNS server of the current connection
$script:DnsServers = @(
    @{ Name = 'Cloudflare: does not filter'; Servers = '1.1.1.1', '1.0.0.1', '2606:4700:4700::1111', '2606:4700:4700::1001'; Doh = 'https://cloudflare-dns.com/dns-query' }
    @{ Name = 'Cloudflare for families: blocks harmful and adult sites'; Servers = '1.1.1.3', '1.0.0.3', '2606:4700:4700::1113', '2606:4700:4700::1003'; Doh = 'https://family.cloudflare-dns.com/dns-query' }
    @{ Name = 'Quad9: blocks harmful sites'; Servers = '9.9.9.9', '149.112.112.112', '2620:fe::fe', '2620:fe::9'; Doh = 'https://dns.quad9.net/dns-query' }
    @{ Name = 'AdGuard: blocks ads and trackers'; Servers = '94.140.14.14', '94.140.15.15', '2a10:50c0::ad1:ff', '2a10:50c0::ad2:ff'; Doh = 'https://dns.adguard-dns.com/dns-query' }
    @{ Name = 'Google: does not filter'; Servers = '8.8.8.8', '8.8.4.4', '2001:4860:4860::8888', '2001:4860:4860::8844'; Doh = 'https://dns.google/dns-query' }
    @{ Name = 'Automatic: from your router or internet provider'; Servers = @(); Doh = '' }
)
function Get-DnsBackup { Join-Path $script:DataDir 'dns-before.json' }
function Get-DnsOptions { $script:DnsServers | ForEach-Object { $_.Name }; if (Test-Path -LiteralPath (Get-DnsBackup)) { 'Back to what you had before' } }
# Connections that lead to the internet, without VPNs. Windows keeps addresses you typed yourself in the registry.
function Get-DnsAdapters {
    foreach ($c in @(Get-NetRoute -DestinationPrefix '0.0.0.0/0', '::/0' -ErrorAction SilentlyContinue | Select-Object -ExpandProperty InterfaceIndex -Unique)) {
        $a = Get-NetAdapter -InterfaceIndex $c -ErrorAction SilentlyContinue; if (-not $a -or $a.Status -ne 'Up' -or -not ($a.HardwareInterface -or $a.InterfaceDescription -like 'Hyper-V Virtual*')) { continue }
        $own = foreach ($v in 'Tcpip', 'Tcpip6') { "$(Get-RegValue "HKLM:\SYSTEM\CurrentControlSet\Services\$v\Parameters\Interfaces\$($a.InterfaceGuid)" 'NameServer')" -split '[,\s]+' | Where-Object { $_ } }
        [pscustomobject]@{ Guid = "$($a.InterfaceGuid)"; Name = $a.Name; Servers = @($own) }
    }
}
function Set-DnsServers($Guid, $Servers) {
    $a = Get-NetAdapter | Where-Object InterfaceGuid -eq $Guid; if (-not $a) { throw 'That network adapter is gone' }
    if (@($Servers).Count) { Set-DnsClientServerAddress -InterfaceIndex $a.ifIndex -ServerAddresses $Servers } else { Set-DnsClientServerAddress -InterfaceIndex $a.ifIndex -ResetServerAddresses }
}
# Windows 11 can encrypt these requests. If that fails it uses the normal way, so the internet keeps working.
function Set-DnsEncryption($Servers, $Template) {
    if (-not (Get-Command Set-DnsClientDohServerAddress -ErrorAction SilentlyContinue)) { return }
    foreach ($s in $Servers) {
        try {
            $x = @{ ServerAddress = $s; AutoUpgrade = $true; AllowFallbackToUdp = $true; ErrorAction = 'Stop' }
            if (Get-DnsClientDohServerAddress -ServerAddress $s -ErrorAction SilentlyContinue) { [void](Set-DnsClientDohServerAddress @x) } else { [void](Add-DnsClientDohServerAddress @x -DohTemplate $Template) }
        } catch { }
    }
}
function Test-DnsWorks {
    Clear-DnsClientCache
    foreach ($try in 1..3) { Step-Window; try { if (Resolve-DnsName 'www.microsoft.com' -Type A -DnsOnly -QuickTimeout -ErrorAction Stop) { return $true } } catch { Start-Sleep -Milliseconds 700 } }
    $false
}
function Set-DnsChoice([int]$Index) {
    if ($Index -lt 0) { throw 'Nothing was chosen' }
    $file = Get-DnsBackup
    if ($Index -eq $script:DnsServers.Count) {
        $old = @(Get-Content -LiteralPath $file -Raw -Encoding UTF8 | ConvertFrom-Json | ForEach-Object { $_ }); $bad = 0
        foreach ($o in $old) { $list = @($o.Servers | Where-Object { $_ -as [Net.IPAddress] }); try { Set-DnsServers "$($o.Guid)" $list } catch { $bad++ } }
        Clear-DnsClientCache; Remove-Item -LiteralPath $file; if ($bad) { throw 'One of your old connections is gone, so it was skipped.' }; return 'DNS: back to what you had before.'
    }
    $d = $script:DnsServers[$Index]; if (-not $d) { throw 'Nothing was chosen' }
    $now = @(Get-DnsAdapters); if (-not $now.Count) { throw 'No internet connection was found. Connect first, then try again.' }
    $worked = Test-DnsWorks
    New-DataDir; $saved = @(if (Test-Path -LiteralPath $file) { Get-Content -LiteralPath $file -Raw -Encoding UTF8 | ConvertFrom-Json | ForEach-Object { $_ } })
    # The first setting of each connection is the one worth keeping.
    $all = $saved + @($now | Where-Object { $_.Guid -notin @($saved | ForEach-Object Guid) }); ConvertTo-Json -InputObject @($all) -Depth 4 | Out-File -LiteralPath $file -Encoding UTF8
    try { if ($d.Doh) { Set-DnsEncryption $d.Servers $d.Doh }; foreach ($a in $now) { Set-DnsServers $a.Guid $d.Servers } } catch { $why = $_.Exception.Message; foreach ($a in $now) { try { Set-DnsServers $a.Guid $a.Servers } catch { } }; throw $why }
    if ($worked -and -not (Test-DnsWorks)) { foreach ($a in $now) { Set-DnsServers $a.Guid $a.Servers }; Clear-DnsClientCache; throw 'Websites could not be found with this server, so your old setting was put back.' }
    "DNS for $(@($now | ForEach-Object Name) -join ', '): $($d.Name)."
}
function Select-Folder($Text) { $d = New-Object Windows.Forms.FolderBrowserDialog -Property @{ Description = $Text }; if ("$($d.ShowDialog())" -eq 'OK') { $d.SelectedPath } }
function Backup-Drivers {
    $to = Select-Folder 'Choose where to save your drivers, best on a USB stick or another drive'; if (-not $to) { return 'Nothing was saved.' }
    $dir = Join-Path $to ('Drivers {0:yyyy-MM-dd HHmm}' -f (Get-Date)); [void](New-Item -ItemType Directory $dir -Force)
    $c = Wait-Program "$env:SystemRoot\System32\pnputil.exe" "/export-driver * `"$dir`""
    $n = @([IO.Directory]::GetFiles($dir, '*.inf', 'AllDirectories')).Count
    if (-not $n) { try { [IO.Directory]::Delete($dir) } catch { }; throw "No drivers were saved (code $c)" }
    "Saved: $(Format-Count $n 'driver') in $dir"; if ($c) { "Some could not be copied (code $c)." }
    'To use them, run Put saved drivers back and choose this folder.'
}
function Get-ExtensionReport {
    'Browser extensions. Nothing was changed.', 'Remove one inside the browser itself. Look closely at any you do not know, above all those marked with !.', ''
    $wide = '<all_urls>|^(\*|https?|http\*)://\*/'
    $total = 0
    foreach ($b in $script:Browsers) {
        foreach ($pr in @(Get-Item -Path "$($b[1])\Default\Extensions", "$($b[1])\Profile *\Extensions" -ErrorAction SilentlyContinue)) {
            $lines = foreach ($e in $pr.GetDirectories()) {
                $v = $e.GetDirectories() | Where-Object { Test-Path -LiteralPath "$($_.FullName)\manifest.json" } | Sort-Object LastWriteTime -Descending | Select-Object -First 1; if (-not $v) { continue }
                $m = try { [IO.File]::ReadAllText("$($v.FullName)\manifest.json") | ConvertFrom-Json } catch { }
                $name = "$($m.name)"
                if ($name -match '^__MSG_(.+)__$') {
                    $key = $Matches[1]; $name = $e.Name
                    foreach ($l in "$($m.default_locale)", 'en', 'en_US') { $f = "$($v.FullName)\_locales\$l\messages.json"; if ($l -and (Test-Path -LiteralPath $f) -and [IO.File]::ReadAllText($f) -match "(?is)`"$([regex]::Escape($key))`"\s*:\s*\{[^{}]*?`"message`"\s*:\s*`"((?:[^`"\\]|\\.)*)`"") { $name = $Matches[1] -replace '\\(["\\/])', '$1'; break } }
                }
                if (-not $name) { $name = $e.Name }
                $asks = @($m.permissions) + @($m.host_permissions) + @($m.content_scripts | ForEach-Object { $_.matches }) | Where-Object { $_ -is [string] }
                $all = @(@($asks) -match $wide).Count -gt 0; $store = "$($m.update_url)" -match '^https://(clients2\.google\.com|edge\.microsoft\.com|extension-updates\.opera\.com)/'
                "  $(if (-not $store) { '!' } else { ' ' }) $name $($m.version)$(if ($all) { '  - can read every website' })$(if (-not $store) { '  - not from a known store' })"
            }
            if ($lines) { "$($b[0]), $($pr.Parent.Name)"; $lines | Sort-Object; $total += @($lines).Count; '' }
        }
    }
    foreach ($f in @(Get-Item -Path "$env:APPDATA\Mozilla\Firefox\Profiles\*\extensions.json" -ErrorAction SilentlyContinue)) {
        $j = try { [IO.File]::ReadAllText($f.FullName) | ConvertFrom-Json } catch { }
        $lines = foreach ($a in $j.addons | Where-Object { $_.type -eq 'extension' -and $_.location -eq 'app-profile' }) { $all = @(@($a.userPermissions.origins) -match $wide).Count -gt 0; $signed = $a.signedState -ge 1; "  $(if ($signed) { ' ' } else { '!' }) $($a.defaultLocale.name) $($a.version)$(if (-not $a.active) { '  - turned off' })$(if ($all) { '  - can read every website' })$(if (-not $signed) { '  - not checked by Mozilla' })" }
        if ($lines) { "Firefox, $($f.Directory.Name)"; $lines | Sort-Object; $total += @($lines).Count; '' }
    }
    if ($total) { "$(Format-Count $total 'extension') found." } else { 'None found.' }
    'Extensions a developer loaded from another folder are not listed.'
}
# ---- Ready-made setups: they only select options. Nothing that lowers security is ever in one.
$script:Setups = @(
    [pscustomobject]@{ Name = 'Gaming'; Note = 'All safe removals, and games get more of your PC'; Without = @(); With = 'Give games more CPU time', 'No Sticky Keys popups in games', 'Keep game volume during calls', 'End task from the taskbar', 'Game Mode on', 'Smoother games in a window', 'Variable refresh rate for more games', 'Start startup apps without a delay', 'Instant menus', 'Show file extensions' }
    [pscustomobject]@{ Name = 'Privacy'; Note = 'Windows and browsers share and remember less'; Without = @(); With = 'Remote Assistance', 'Anonymous network access', 'Nearby sharing', 'Clipboard syncing between devices', 'Speech model downloads', 'Resume from phone', 'Settings sync', 'Recent files and most used apps', 'Chrome AI features', 'Copilot in Word, Excel, PowerPoint and OneNote', 'Copilot in the Edge address bar and new tabs', 'Copilot on the taskbar' }
    [pscustomobject]@{ Name = 'Work or school'; Note = 'Keeps Teams, Outlook and Copilot, removes the ads'; Without = 'Office, Outlook and Teams promos', 'Copilot and built-in AI apps', 'Removed apps coming back', 'Windows AI, Copilot, Recall and Widgets', 'AI features in Edge', 'Windows AI service', 'Demo, fax, maps and remote registry services'; With = 'Show file extensions', 'Ask before deleting files', 'Allow long file paths', 'Block unwanted programs', 'Keep the default printer you choose' }
    [pscustomobject]@{ Name = 'Light laptop'; Note = 'Fewer programs in the background, longer on battery'; Without = @(); With = 'Store apps running in the background', 'Chrome running in the background', 'Brave running in the background', 'Transparency and animations', 'File Explorer does not wait in the background', 'Separate process for every service', 'Battery percentage on the taskbar' }
)
function Get-SetupIds($Setup) { @($script:Catalog | Where-Object { $_.Level -ne 'Weakens security' -and (($_.Level -eq 'Recommended' -and $_.Name -notin $Setup.Without) -or $_.Name -in $Setup.With) } | ForEach-Object Id) }
function Show-Setups {
    if (-not (Show-Ask 'Choose a setup' 'It selects options for you. Nothing changes until you apply them.' 'Show me' 'Cancel' '' @($script:Setups | ForEach-Object { "$($_.Name): $($_.Note)" }))) { return }
    if ($script:Picked -lt 0) { return }
    $ids = Get-SetupIds $script:Setups[$script:Picked]; Show-Choices $ids
    if (-not @($script:Rows | Where-Object On).Count) { [void](Show-Ask 'All done already' 'Everything in this setup is already in place on this PC.' 'OK') }
}
# ---- Before and after: a few numbers from the first time this app looked at the PC
function Get-Facts {
    $os = Get-CimInstance Win32_OperatingSystem -Property TotalVisibleMemorySize, FreePhysicalMemory; $d = New-Object IO.DriveInfo $env:SystemDrive
    $boot = try { @(Get-WinEvent -FilterHashtable @{ LogName = 'Microsoft-Windows-Diagnostics-Performance/Operational'; Id = 100 } -MaxEvents 1 -ErrorAction Stop | ForEach-Object { $e = $_; ([xml]$e.ToXml()).Event.EventData.Data | Where-Object Name -eq 'MainPathBootTime' | ForEach-Object { [long]$_.'#text' } })[0] } catch { 0 }
    [pscustomobject]@{ When = (Get-Date -Format 'yyyy-MM-dd HH:mm'); Free = [long]$d.AvailableFreeSpace; Memory = [long]($os.TotalVisibleMemorySize - $os.FreePhysicalMemory) * 1KB; Processes = @(Get-Process).Count
        Services = @(Get-Service | Where-Object Status -eq 'Running').Count; Startup = @(Get-StartupEntries | Where-Object On).Count; Apps = @($script:Apps).Count; Boot = [long]$boot }
}
function Get-Before { $f = Join-Path $script:DataDir 'before.json'; if (Test-Path -LiteralPath $f) { try { $b = Get-Content -LiteralPath $f -Raw -Encoding UTF8 | ConvertFrom-Json; if ($b.When) { $b } } catch { } } }
function Save-Before($Facts) { New-DataDir; $Facts | ConvertTo-Json | Out-File -LiteralPath (Join-Path $script:DataDir 'before.json') -Encoding UTF8 }
# Name, then, now, and whether it got better (1), worse (-1) or neither (0).
function Get-Changes($Then, $Now) {
    $line = { param($name, $a, $b, $text, [bool]$more, [long]$least) $d = [long]$b - [long]$a; $good = if ([Math]::Abs($d) -lt $least) { 0 } elseif (($d -gt 0) -eq $more) { 1 } else { -1 }; [pscustomobject]@{ Name = $name; Then = (& $text $a); Now = (& $text $b); Good = $good } }
    $size = { param($n) Format-Size $n }; $plain = { param($n) "$n" }; $sec = { param($n) '{0:N0} s' -f ($n / 1000) }
    & $line 'Free space on the Windows drive' $Then.Free $Now.Free $size $true 100MB
    & $line 'Memory in use' $Then.Memory $Now.Memory $size $false 200MB
    & $line 'Running processes' $Then.Processes $Now.Processes $plain $false 5
    & $line 'Running services' $Then.Services $Now.Services $plain $false 1
    & $line 'Programs that start with Windows' $Then.Startup $Now.Startup $plain $false 1
    & $line 'Windows and Store apps' $Then.Apps $Now.Apps $plain $false 1
    if ($Then.Boot -gt 0 -and $Now.Boot -gt 0) { & $line 'Start of Windows until the desktop' $Then.Boot $Now.Boot $sec $false 1000 }
}
function Update-Compare {
    $u = $script:UI; $b = Get-Before; $u.Compare.Visibility = 'Collapsed'; if (-not $b -or -not $script:Facts) { return }
    $u.CompareText.Text = "Compared with $($b.When). Memory and processes change all day, so look right after a restart."; $u.CompareList.Children.Clear()
    foreach ($c in Get-Changes $b $script:Facts) {
        $l = New-Line $c.Name $(if ($c.Then -eq $c.Now) { $c.Now } else { "$($c.Then) $([char]0x2192) $($c.Now)" })
        if ($c.Good) { $l.Children[0].SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, $(if ($c.Good -gt 0) { 'Accent' } else { 'Warn' })) }; [void]$u.CompareList.Children.Add($l)
    }
    $u.Compare.Visibility = 'Visible'
}
# ---- Is there a newer version of this app? Only asked when the user clicks.
$script:NewsUrl = 'https://api.github.com/repos/09axel10/WinUltimate-Utility/releases/latest'; $script:HomeUrl = 'https://github.com/09axel10/WinUltimate-Utility/releases/latest'
function Get-NewestVersion {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $old = $ProgressPreference; $ProgressPreference = 'SilentlyContinue'
    try { $r = Invoke-RestMethod $script:NewsUrl -UseBasicParsing -TimeoutSec 20 -UserAgent 'WinUltimate' } finally { $ProgressPreference = $old }
    $v = [regex]::Match("$($r.tag_name)", '^v?(\d+\.\d+\.\d+)$').Groups[1].Value; if (-not $v) { throw 'GitHub gave no version number' }; [version]$v
}
function Test-NewVersion {
    Set-Busy $true 'Asking GitHub...'
    $new = $null; $why = ''; try { $new = Get-NewestVersion } catch { $why = $_.Exception.Message } finally { Set-Busy $false; Show-Page 'Settings' }
    if (-not $new) { [void](Show-Ask 'The check did not work' $why 'OK'); return }
    if ($new -gt [version]$script:Version) { if (Show-Ask "Version $new is ready" "You have $($script:Version). Download the ZIP, unpack it and use the new folder. Your undo information and settings stay." 'Open the download page' 'Later') { Start-Process explorer.exe $script:HomeUrl } }
    else { [void](Show-Ask 'You have the newest version' "Version $($script:Version)." 'OK') }
}
# ---- Which programs have a new version, from winget's own list
function Read-UpdateTable($Text) {
    $l = @($Text -split "`r?`n" | ForEach-Object { ($_ -split "`r")[-1] }); $seen = @{}
    for ($n = 1; $n -lt $l.Count; $n++) {
        if ($l[$n] -notmatch '^-{20,}\s*$') { continue }
        # The titles are in the language of Windows, so only their places count: name, id, version, new version, source.
        $h = @([regex]::Matches($l[$n - 1], '\S+(?: \S+)*(?=\s{2,}|\s*$)')); if ($h.Count -ne 5) { $h = @([regex]::Matches($l[$n - 1], '\S+')) }; if ($h.Count -lt 4) { continue }
        $at = @($h | ForEach-Object Index) + 100000
        for ($k = $n + 1; $k -lt $l.Count -and $l[$k].Trim(); $k++) {
            $row = $l[$k]; if ($row.Length -le $at[3]) { break }
            $c = @(0..3 | ForEach-Object { $row.Substring($at[$_], [Math]::Min($at[$_ + 1], $row.Length) - $at[$_]).Trim() })
            if ($c[1] -notmatch '^[\w.+-]+$' -or -not $c[3] -or $seen[$c[1]]) { continue }; $seen[$c[1]] = 1
            [pscustomobject]@{ Id = "update/$($c[1])"; Level = 'Updates ready'; Kind = 'update'; Name = $c[0]; Targets = @($c[1]); Note = "$($c[2]) $([char]0x2192) $($c[3])"; Size = [long]0 }
        }
    }
}
function Get-ProgramUpdates {
    $w = Get-Command winget.exe -ErrorAction SilentlyContinue; if (-not $w) { throw 'App Installer (winget) is missing. Get it from the Microsoft Store.' }
    $o = [IO.Path]::GetTempFileName()
    try {
        $p = Start-Process $w.Source -ArgumentList 'upgrade --include-unknown --source winget --disable-interactivity --accept-source-agreements' -WindowStyle Hidden -PassThru -RedirectStandardOutput $o; $null = $p.Handle; $end = (Get-Date).AddMinutes(2)
        while (-not $p.HasExited) { if ($script:StopNow -or (Get-Date) -gt $end) { $p.Kill(); throw 'winget did not answer' }; Step-Window; Start-Sleep -Milliseconds 100 }
        $l = @(Read-UpdateTable ([IO.File]::ReadAllText($o, [Text.Encoding]::UTF8))); if (-not $l -and $p.ExitCode -notin 0, -1978335189, -1978335212) { throw "winget stopped with code $($p.ExitCode)" }; $l
    } finally { Remove-Item -LiteralPath $o -ErrorAction SilentlyContinue }
}
function Open-Updates {
    Set-Busy $true 'Looking for new versions...'; $script:UI.Stop.Content = 'Stop'; $script:UI.Stop.Visibility = 'Visible'; $why = ''
    try { $script:UpdateRows = @(Get-ProgramUpdates) } catch { $why = $_.Exception.Message; $script:UpdateRows = @() } finally { Set-Busy $false }
    if ($why) { [void](Show-Ask 'The check did not work' $why 'OK'); Show-Page 'Tools'; return }; Show-Page 'Updates'
}
# ---- Which apps can use the camera, the microphone and the location
$script:AccessKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore'; $script:AccessKeyPc = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore'
function Get-AccessItems {
    if ($script:SkipUserSettings) { return }
    if (-not $script:StoreNames) { [void]@(Get-StoreApps) }
    foreach ($c in 'webcam', 'microphone', 'location') {
        $key = "$($script:AccessKey)\$c"; $what = @{ webcam = 'camera'; microphone = 'microphone'; location = 'location' }[$c]
        $new = { param($name, $path, $note) $on = (Get-RegValue $path 'Value') -ne 'Deny'; [pscustomobject]@{ Id = "access/$c/$name"; Level = "Access $c"; Kind = 'access'; Name = $name; Targets = @($path); Note = $note; On = $on; What = $what } }
        & $new 'All apps' $key $(if ((Get-RegValue "$($script:AccessKeyPc)\$c" 'Value') -eq 'Deny') { 'Turned off for the whole PC in Windows Settings, so this switch does nothing now' } else { "The main switch for the $what" })
        & $new 'All desktop programs' "$key\NonPackaged" 'Windows has one switch for all programs that are not from the Store'
        foreach ($k in @(Get-RegKids $key | Where-Object { $_ -ne 'NonPackaged' } | Sort-Object)) {
            $n = "$($script:StoreNames[$k])"; if (-not $n) { $n = ($k -replace '_[^_]+$', '' -replace '^[^.]+\.', '') }; & $new $n "$key\$k" (Get-UsedText "$key\$k")
        }
        foreach ($k in @(Get-RegKids "$key\NonPackaged")) {
            $p = $k -replace '#', '\'; $t = Get-UsedText "$key\NonPackaged\$k"; if (-not $t) { continue }
            [pscustomobject]@{ Id = "access/$c/$k"; Level = "Access $c"; Kind = 'accessinfo'; Name = [IO.Path]::GetFileName($p); Targets = @($p); Note = "$t`n$p"; On = $true; What = $what }
        }
    }
}
function Get-UsedText($Path) { $t = Get-RegValue $Path 'LastUsedTimeStart'; if ($t -as [long]) { if ((Get-RegValue $Path 'LastUsedTimeStop') -eq 0) { 'Using it right now' } else { "Last used $([DateTime]::FromFileTime([long]$t).ToString('g'))" } } else { '' } }
function Set-Access($Item) {
    if ($Item.Kind -ne 'access' -or -not $Item.Targets[0].StartsWith("$($script:AccessKey)\")) { throw 'Not an app permission' }
    $v = if ($Item.On) { 'Deny' } else { 'Allow' }; Set-RegValue $Item.Targets[0] 'Value' $v
    if ((Get-RegValue $Item.Targets[0] 'Value') -ne $v) { throw 'Windows kept it' }; $Item.On = -not $Item.On
}
function Switch-Access($Row) {
    $i = $Row.Item
    if ($i.Kind -eq 'accessinfo') { [void](Show-Ask $i.Name 'Windows cannot block a single desktop program. Use the switch for all desktop programs above.' 'OK'); return }
    $at = $script:UI.List.Items.IndexOf($Row)
    try { Set-Access $i } catch { [void](Show-Ask 'That did not work' $_.Exception.Message 'OK') }
    $find = $script:UI.Search.Text; Show-Page 'Access'; $script:UI.Search.Text = $find; if ($at -ge 0 -and $at -lt $script:UI.List.Items.Count) { $script:UI.List.ScrollIntoView($script:UI.List.Items[$at]) }
}
# ---- Restore points
function Get-PointItems {
    $all = @(Get-ComputerRestorePoint -ErrorAction Stop -WarningAction SilentlyContinue | Sort-Object SequenceNumber -Descending)
    foreach ($p in $all) {
        $t = try { [Management.ManagementDateTimeConverter]::ToDateTime($p.CreationTime).ToString('g') } catch { "$($p.CreationTime)" }
        [pscustomobject]@{ Id = "point/$($p.SequenceNumber)"; Level = 'Points'; Kind = 'point'; Name = "$($p.Description)"; Targets = @([int]$p.SequenceNumber); Note = $t; Size = [long]0; Newest = $p -eq $all[0] }
    }
}
function Remove-Point($Item) { if ($Item.Kind -ne 'point' -or $Item.Targets[0] -le 0) { throw 'Not a restore point' }; Add-Native; $c = [WinUlt.Native]::SRRemoveRestorePoint([int]$Item.Targets[0]); if ($c) { throw "Windows kept it (code $c)" } }
function New-Point {
    Set-Busy $true 'Making a restore point...'; $ok = $false; try { $ok = New-RestorePoint } finally { Set-Busy $false; Show-Page 'Points' }
    if ($ok) { [void](Show-Ask 'Restore point made' 'It is at the top of the list.' 'OK') } elseif (Show-Ask 'No restore point could be made' 'System Protection is probably turned off in Windows. Turn it on for your Windows drive in the window that opens.' 'Open System Protection' 'Cancel') { Start-Process "$env:SystemRoot\System32\SystemPropertiesProtection.exe" }
}
function Invoke-Points($Items) {
    $items = @($Items); if (-not $items.Count -or $script:Busy) { return }
    if (-not (Show-Ask "Delete $(Format-Count $items.Count 'restore point')?" (@($items | ForEach-Object { "$($_.Name), $($_.Note)" }) -join "`n") 'Delete now' 'Cancel' "This cannot be undone.$(if ($items | Where-Object Newest) { ' The newest one is among them, and it is the one you are most likely to need.' })")) { return }
    $ok = 0; $bad = @(); Set-Busy $true 'Deleting...'
    try { foreach ($i in $items) { try { Remove-Point $i; $ok++ } catch { $bad += "$($i.Name): $($_.Exception.Message)" }; Step-Window } } finally { Set-Busy $false; Show-Page 'Points' }
    [void](Show-Ask "$(Format-Count $ok 'restore point') deleted" ((@(if ($bad) { 'Needs a look:' }) + $bad) -join "`n") 'OK')
}
# ---- Delete files for good
function Select-ShredFiles { $d = New-Object Microsoft.Win32.OpenFileDialog -Property @{ Multiselect = $true; Title = 'Choose the files to delete for good'; DereferenceLinks = $false }; if ($d.ShowDialog($script:Form)) { $d.FileNames } }
function Test-ShredFile($Path) {
    if ($Path -notmatch '^[A-Za-z]:\\' -or $Path -match '\\\.\.?\\') { return 'only files on a drive of this PC' }
    foreach ($r in $env:SystemRoot, $env:ProgramFiles, ${env:ProgramFiles(x86)}, $env:ProgramData, "$env:SystemDrive\Recovery", "$env:SystemDrive\Boot") { if ($r -and $Path.StartsWith("$r\", [StringComparison]::OrdinalIgnoreCase)) { return 'Windows or a program needs this folder' } }
    if ([IO.Path]::GetDirectoryName($Path).Length -le 3 -and $Path -match '\\(pagefile|swapfile|hiberfil)\.sys$|\\bootmgr$') { return 'Windows needs this file' }
    if (Test-Kept $Path) { return 'it is in a folder you never want cleaned' }
    if ((New-Object IO.DriveInfo $Path.Substring(0, 1)).DriveType -eq 'Network') { return 'it is on another PC' }
}
function Get-MediaType($Letter) { try { "$((Get-Partition -DriveLetter $Letter -ErrorAction Stop | Get-Disk | Get-PhysicalDisk).MediaType)" } catch { '' } }
function Get-ShredNote($Files) {
    $kinds = @($Files | ForEach-Object { $_.Substring(0, 1).ToUpper() } | Select-Object -Unique | ForEach-Object { Get-MediaType $_ })
    "Nobody can get these back, not even you. $(if (@($kinds | Where-Object { $_ -ne 'HDD' }).Count) { 'On an SSD or USB stick, parts can stay behind where no program can reach them. Only BitLocker protects those. ' })Copies in backups, restore points and the cloud stay."
}
function Remove-ForGood($Files) {
    Add-Native; $ok = 0; $sum = [long]0; $bad = @()
    foreach ($f in @($Files)) {
        $why = try { Test-ShredFile $f } catch { $_.Exception.Message }
        if (-not $why) { $j = [WinUlt.Shred]::Start($f); while (-not $j.Done) { Step-Window; Start-Sleep -Milliseconds 20 }; $why = $j.Error; $sum += $j.Bytes }
        if ($why) { $bad += "$([IO.Path]::GetFileName($f)): $why" } else { $ok++ }
    }
    if ($bad) { throw "$(Format-Count $ok 'file') deleted. Left alone:`n$($bad -join "`n")" }
    "$(Format-Count $ok 'file') deleted for good ($(Format-Size $sum))."
}
# ---- One search for every page
$script:FindIcons = @{ Strip = 0xE9E9; Clean = 0xE74D; Back = 0xE7A7; Tools = 0xE90F; Install = 0xE896; Programs = 0xE71D }
function Open-Find {
    $q = $script:UI.FindBox.Text.Trim(); if (-not $q -or $script:Busy) { return }
    Set-Busy $true 'Searching...'
    try {
        $script:FindRows = @(foreach ($p in 'Strip', 'Clean', 'Back', 'Tools', 'Install', 'Programs') { $script:UI.Progress.Value += 15; Step-Window -Now; foreach ($r in @(Get-PageRows $p)) { New-Row ([pscustomobject]@{ Kind = 'find'; Page = $p; Id = $r.Item.Id }) $r.Name $r.Note "Find $p" $r.Right 0 $r.Warn ([char]$script:FindIcons[$p]) } })
    } finally { Set-Busy $false }
    Show-Page 'Find'; $script:UI.Search.Text = $q; $script:UI.Search.CaretIndex = $q.Length; [void]$script:UI.Search.Focus()
}
function Open-Found($Item) {
    $script:UI["Nav$($Item.Page)"].IsChecked = $true
    $r = $script:Rows | Where-Object { $_.Item.Id -eq $Item.Id } | Select-Object -First 1
    if ($r) { $script:UI.List.ScrollIntoView($r); $script:UI.List.UpdateLayout(); $script:UI.List.ScrollIntoView($r); $script:UI.List.SelectedItem = $r }
}
# ---- Tools with ideas from Dism++
function Remove-OldRestorePoints {
    Add-Native; $all = @(Get-ComputerRestorePoint -WarningAction SilentlyContinue | Sort-Object SequenceNumber); if ($all.Count -lt 2) { return 'Restore points: only one was left, so it stayed.' }
    $n = 0; foreach ($p in $all[0..($all.Count - 2)]) { if ([WinUlt.Native]::SRRemoveRestorePoint([int]$p.SequenceNumber) -eq 0) { $n++ } }
    if (-not $n) { throw 'Windows kept them' }; "Restore points: $n removed, the newest one stayed."
}
function Restore-Drivers {
    $from = Select-Folder 'Choose the folder with your saved drivers'; if (-not $from) { return 'Nothing was installed.' }
    $n = @([IO.Directory]::GetFiles($from, '*.inf', 'AllDirectories')).Count; if (-not $n) { throw 'There are no drivers in that folder' }
    $c = Wait-Program "$env:SystemRoot\System32\pnputil.exe" "/add-driver `"$($from.TrimEnd('\'))\*.inf`" /subdirs /install"
    # 259 means every device already has this driver or a better one.
    if ($c -notin 0, 259, 3010) { throw "Windows could not add all of them (code $c)" }
    "Drivers: $n offered to Windows. It uses those that are better than what it has.$(if ($c -eq 3010) { ' Restart your PC to finish.' })"
}
function Get-UpdateList {
    @(Get-WindowsPackage -Online | Where-Object { "$($_.PackageState)" -eq 'Installed' -and $_.PackageName -match '^Package_for_(RollupFix|KB|DotNetRollup)' } | Sort-Object InstallTime -Descending | Select-Object -First 6 | ForEach-Object {
        $kb = [regex]::Match($_.PackageName, 'KB\d+').Value; $v = ($_.PackageName -split '~')[-1]
        [pscustomobject]@{ Package = $_.PackageName; Name = "$($_.InstallTime.ToString('d')): $(if ($kb) { $kb } elseif ($_.PackageName -match 'DotNet') { '.NET update' } else { 'Windows update' }) $v" } })
}
function Remove-Update([int]$Index) {
    $x = @($script:UpdateList)[$Index]; if ($Index -lt 0 -or -not $x -or $x.Package -notmatch '^Package_for_[\w.~-]+$') { throw 'Nothing was chosen' }
    $c = Wait-Program dism.exe "/Online /Remove-Package /PackageName:$($x.Package) /NoRestart /Quiet"
    if ($c -notin 0, 3010) { throw "Windows does not let this one go (code $c)" }; 'Update: removed after you restart. Windows Update may offer it again; you can pause updates in Settings.'
}
function Get-BackupDrives {
    $sys = New-Object IO.DriveInfo $env:SystemDrive; $need = $sys.TotalSize - $sys.TotalFreeSpace
    @([IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -in 'Fixed', 'Removable' -and $_.IsReady -and $_.DriveFormat -eq 'NTFS' -and $_.Name -ne $sys.Name -and $_.AvailableFreeSpace -gt $need })
}
function Backup-Windows([int]$Index) {
    $d = @($script:BackupDrives)[$Index]; if ($Index -lt 0 -or -not $d) { throw 'Nothing was chosen' }
    $to = $d.Name.TrimEnd('\'); $c = Wait-Program "$env:SystemRoot\System32\wbadmin.exe" "start backup -backupTarget:$to -include:$env:SystemDrive -allCritical -quiet"
    if ($c) { throw "Windows could not finish the backup (code $c)" }
    "Backup: saved on $to in the folder WindowsImageBackup. To put it back: hold Shift while you click Restart, then Troubleshoot, Advanced options, System Image Recovery."
}
function Edit-Hosts {
    $f = "$env:SystemRoot\System32\drivers\etc\hosts"; if (-not (Test-Path -LiteralPath $f)) { throw 'Windows has no hosts file' }
    New-DataDir; $copy = Join-Path $script:DataDir ('hosts {0:yyyy-MM-dd HHmmss}.txt' -f (Get-Date)); Copy-Item -LiteralPath $f -Destination $copy
    Start-Process notepad.exe "`"$f`""; "The hosts file was opened in Notepad. A copy of how it was is in $copy"
}
function Set-WindowsCompact([bool]$On) {
    $c = Wait-Program "$env:SystemRoot\System32\compact.exe" "/CompactOS:$(if ($On) { 'always' } else { 'never' })"; if ($c) { throw "Windows could not do this (code $c)" }
    if ($On) { 'Windows files: compressed.' } else { 'Windows files: back to normal size.' }
}
# ---- Windows setup files. The original file is only read.
function Select-Image($Filter) { $d = New-Object Microsoft.Win32.OpenFileDialog -Property @{ Filter = $Filter; Title = 'Choose a Windows image' }; if ($d.ShowDialog($script:Form)) { $d.FileName } }
function Get-ImageList($File) { @(Get-WindowsImage -ImagePath $File | ForEach-Object { [pscustomobject]@{ Index = [int]$_.ImageIndex; Name = "$($_.ImageName)"; Size = [long]$_.ImageSize } }) }
function Select-Edition($File, $Yes) {
    $l = @(Get-ImageList $File); if ($l.Count -lt 2) { return $l[0] }
    if (Show-Ask 'Choose an edition' 'This file holds more than one.' $Yes 'Cancel' '' @($l | ForEach-Object { "$($_.Name) ($(Format-Size $_.Size))" })) { $l[$script:Picked] }
}
function Get-FreeName($Folder, $Name, $Ext) { $f = Join-Path $Folder "$Name$Ext"; $n = 2; while (Test-Path -LiteralPath $f) { $f = Join-Path $Folder "$Name ($n)$Ext"; $n++ }; $f }
function Convert-Image($File, [int]$Index) {
    $esd = [IO.Path]::GetExtension($File) -eq '.esd'; $to = Get-FreeName ([IO.Path]::GetDirectoryName($File)) "$([IO.Path]::GetFileNameWithoutExtension($File)) converted" $(if ($esd) { '.wim' } else { '.esd' })
    $c = Wait-Program dism.exe "/Export-Image /SourceImageFile:`"$File`" /SourceIndex:$Index /DestinationImageFile:`"$to`" /Compress:$(if ($esd) { 'max' } else { 'recovery' }) /CheckIntegrity"
    if ($c) { if (Test-Path -LiteralPath $to) { [IO.File]::Delete($to) }; throw "It could not be converted (code $c). A protected ESD from Windows Update does not work." }; "Saved: $to ($(Format-Size (Get-Item -LiteralPath $to).Length))"
}
function Split-Image($File, [int]$Size = 3800) {
    $dir = Get-FreeName ([IO.Path]::GetDirectoryName($File)) "$([IO.Path]::GetFileNameWithoutExtension($File)) split" ''; [void](New-Item -ItemType Directory $dir)
    $c = Wait-Program dism.exe "/Split-Image /ImageFile:`"$File`" /SWMFile:`"$dir\install.swm`" /FileSize:$Size /CheckIntegrity"; $n = @([IO.Directory]::GetFiles($dir, '*.swm')).Count
    if ($c -or -not $n) { throw "It could not be split (code $c)" }; "Saved: $(Format-Count $n 'part') in $dir. Put them in the sources folder of your USB stick instead of install.wim."
}
function Open-Image($File, [int]$Index) {
    $to = Get-FreeName "$env:SystemDrive\" 'Windows image' ''; [void](New-Item -ItemType Directory $to)
    $c = Wait-Program dism.exe "/Mount-Image /ImageFile:`"$File`" /Index:$Index /MountDir:`"$to`" /ReadOnly"; if ($c) { [IO.Directory]::Delete($to); throw "It could not be opened (code $c)" }
    Open-InExplorer $to; "Opened as $to. You can copy files out. Use Close an opened image when you are done."
}
function Close-Images {
    $l = @(Get-WindowsImage -Mounted | Where-Object { $_.Path -like "$env:SystemDrive\Windows image*" }); if (-not $l) { return 'No image is open.' }
    foreach ($m in $l) { $c = Wait-Program dism.exe "/Unmount-Image /MountDir:`"$($m.Path)`" /Discard"; if ($c) { throw "$($m.Path) is still in use. Close its windows and try again (code $c)." }; if (-not [IO.Directory]::EnumerateFileSystemEntries($m.Path).GetEnumerator().MoveNext()) { [IO.Directory]::Delete($m.Path) } }
    "Closed: $(Format-Count $l.Count 'image')."
}
function Invoke-ImageTool($Name) {
    if ($Name -eq 'wimclose') { return Close-Images }
    $f = Select-Image $(if ($Name -in 'wimsplit', 'wimopen') { 'Windows image (*.wim)|*.wim' } else { 'Windows image (*.wim;*.esd)|*.wim;*.esd' }); if (-not $f) { return 'Nothing was chosen.' }
    if ($Name -eq 'wimlook') { return @("$([IO.Path]::GetFileName($f)) holds:") + @(Get-ImageList $f | ForEach-Object { "$($_.Index). $($_.Name) ($(Format-Size $_.Size) installed)" }) }
    if ($Name -eq 'wimsplit') { return Split-Image $f }
    $e = Select-Edition $f 'Continue'; if (-not $e) { return 'Nothing was chosen.' }
    if ($Name -eq 'wimopen') { Open-Image $f $e.Index } else { Convert-Image $f $e.Index }
}
# Returns a line for the result box, or nothing.
function Invoke-Tool($Name) {
    switch ($Name) {
        'smooth'     { Show-TextFile 'smoothness.txt' (Get-SmoothReport (Get-SmoothFacts)); 'The smoothness check was opened.' }
        'startup'    { Show-TextFile 'slow-startup.txt' (Get-StartupReport); 'The startup report was opened.' }
        'report'     { Show-TextFile 'health-report.txt' (Get-HealthReport); 'The health report was opened.' }
        'duplicates' { Show-TextFile 'duplicates.txt' (Get-DuplicateReport (@('Desktop', 'MyDocuments', 'MyPictures', 'MyVideos', 'MyMusic' | ForEach-Object { [Environment]::GetFolderPath($_) }) + (Get-DownloadsFolder))); 'The list of duplicate files was opened.' }
        'scan'       {
            $mp = "$env:ProgramFiles\Windows Defender\MpCmdRun.exe"
            if (-not (Test-Path -LiteralPath $mp)) { throw 'Windows Defender was not found' }
            [void](Wait-Program $mp '-SignatureUpdate')
            switch (Wait-Program $mp '-Scan -ScanType 1') { 0 { 'Virus scan: no threats left.' } 2 { 'Virus scan: open Windows Security, it needs your attention or the scan could not finish.' } default { throw "The scan stopped with code $_" } }
        }
        'trim'       {
            $d = @(Get-Volume | Where-Object { $_.DriveLetter -and $_.DriveType -eq 'Fixed' -and $_.FileSystem -eq 'NTFS' } | ForEach-Object { "$($_.DriveLetter):" })
            $c = Wait-Program defrag.exe "$($d -join ' ') /O"; if ($c) { throw "defrag stopped with code $c" }; "Tuned up: $($d -join ' ')"
        }
        'disk'       { $r = "$(Repair-Volume -DriveLetter $env:SystemDrive[0] -Scan)"; if ($r -eq 'NoErrorsFound') { 'Windows drive: no errors found.' } else { "Windows drive: $r. Run chkdsk $env:SystemDrive /spotfix as admin, then restart." } }
        'repair'     {
            $c = Wait-Program dism.exe '/Online /Cleanup-Image /RestoreHealth /NoRestart'; if ($c -notin 0, 3010) { throw "DISM stopped with code $c" }
            $c = Wait-Program sfc.exe '/scannow'; if ($c) { throw "sfc stopped with code $c. Details are in $env:SystemRoot\Logs\CBS\CBS.log" }; 'Windows files: checked and repaired where needed.'
        }
        'shred'      { Remove-ForGood $script:ShredFiles }
        'extensions' { Show-TextFile 'browser-extensions.txt' (Get-ExtensionReport); 'The list of browser extensions was opened.' }
        'icons'      { Repair-Icons }
        'store'      { Reset-Store }
        'dnsserver'  { Set-DnsChoice $script:Picked }
        'drivers'    { Backup-Drivers }
        'internet'   { Repair-Internet }
        'update'     { Repair-WindowsUpdate }
        'drives'     { Show-TextFile 'drive-health.txt' (Get-DriveReport (Get-DriveHealth)); 'The drive and battery report was opened.' }
        'driversback' { Restore-Drivers }
        'removeupdate' { Remove-Update $script:Picked }
        'features'   { Start-Process "$env:SystemRoot\System32\OptionalFeatures.exe"; 'The list of Windows features was opened.' }
        'hosts'      { Edit-Hosts }
        'compact'    { if ($script:Picked -lt 0) { throw 'Nothing was chosen' }; Set-WindowsCompact ($script:Picked -eq 0) }
        'backupwin'  { Backup-Windows $script:Picked }
        { $_ -like 'wim*' } { Invoke-ImageTool $Name }
        'dns'        { Clear-DnsClientCache; 'The DNS cache is empty.' }
        'uninstall'  { Start-Process explorer.exe 'ms-settings:appsfeatures'; 'Windows Settings was opened.' }
    }
}
function Set-CleanSchedule([bool]$On) {
    if (-not $On) { Unregister-ScheduledTask -TaskName $script:CleanTask -Confirm:$false; return }
    New-DataDir
    # Its own copy, so the task still works if you move the program. It runs without admin rights.
    $copy = Join-Path $script:DataDir 'WinUltimate.ps1'
    if ($PSCommandPath -ne $copy) { Copy-Item -LiteralPath $PSCommandPath -Destination $copy -Force }
    $act = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$copy`" -Clean"
    $set = New-ScheduledTaskSettingsSet -StartWhenAvailable -RunOnlyIfIdle -IdleDuration '00:10:00' -IdleWaitTimeout '08:00:00' -DontStopOnIdleEnd -ExecutionTimeLimit '00:30:00'
    $who = New-ScheduledTaskPrincipal -UserId ([Security.Principal.WindowsIdentity]::GetCurrent().Name) -LogonType Interactive -RunLevel Limited
    [void](Register-ScheduledTask -TaskName $script:CleanTask -Action $act -Trigger (New-ScheduledTaskTrigger -Daily -At '12:00') -Settings $set -Principal $who -Force)
}

# ---- Clean up: scan and run
function Update-CleanScan($Only) {
    if ($script:SkipUserSettings) { $script:CleanItems = @(); return }
    Initialize-CleanCatalog; $jobs = @{}
    if (-not $Only -and (Test-Admin)) { Add-Native; foreach ($i in $script:CleanCatalog) { if ($i.Kind -eq 'winclean') { $jobs[$i.Id] = @(foreach ($h in $i.Targets) { [WinUlt.DiskCleanup]::Start($h, $false) }) } } }
    foreach ($i in $script:CleanCatalog) {
        if ($Only -and $i.Level -ne $Only) { continue }
        switch ($i.Kind) {
            { $_ -in 'files', 'delivery' } { $all = [IO.FileInfo[]]@(foreach ($r in $i.Targets) { Get-JunkFiles $r }); Add-Native; $i.Size = [WinUlt.Junk]::Size($all); $i.Count = $all.Count; $i.Top = [WinUlt.Junk]::Biggest($all, 100); $i.Show = $i.Size -gt 0 }
            'winclean' { }
            'oldrestore' { $i.Show = (Test-Admin) -and @(Read-Part 'restore points' { Get-ComputerRestorePoint -WarningAction SilentlyContinue }).Count -gt 1 }
            'bin'      { Add-Native; $n = [WinUlt.Native]::RecycleBin(); $i.Size = $n[0]; $i.Show = $n[1] -gt 0 }
            'recent'   { $i.Show = @($i.Targets | Where-Object { Test-Path -LiteralPath $_ }).Count -gt 0 }
            default    { $i.Show = $true }
        }
        Step-Window
    }
    foreach ($i in $script:CleanCatalog) { if ($jobs[$i.Id]) { foreach ($j in $jobs[$i.Id]) { while (-not $j.Done) { Step-Window; Start-Sleep -Milliseconds 15 }; if (-not $j.Error) { $i.Size += $j.Bytes } }; $i.Show = $i.Size -gt 0 } }
    if ($Only) { $script:CleanItems = @($script:CleanCatalog | Where-Object Show); return }
    foreach ($e in @(Get-StartupEntries | Where-Object { $_.On -and $_.Name -notmatch $script:KeepStartup })) { Add-Clean 'Startup programs' startup "Do not start $($e.Name)" $e.Id 'You can still open it yourself; Add back turns it on again'; $script:CleanCatalog[$script:CleanCatalog.Count - 1].Show = $true }
    foreach ($t in @(Read-Part 'startup tasks' { Get-StartupTasks | Where-Object On })) { Add-Clean 'Startup programs' startask "Do not run $($t.Name) by itself" $t.Path "Runs $($t.When)$(if ($t.Maker) { ", by $($t.Maker)" }). If it updates a program, update that one yourself"; $x = $script:CleanCatalog[$script:CleanCatalog.Count - 1]; $x.Id = "startask/$($t.Path)"; $x.Show = $true }
    foreach ($e in @(Get-Leftovers)) { Add-Clean 'Leftovers in the registry' leftover $e.Name $e.Target $e.Note; $script:CleanCatalog[$script:CleanCatalog.Count - 1].Show = $true }
    foreach ($e in @(Get-DeadShortcuts)) { Add-Clean 'Leftovers in the registry' shortcut $e.Name $e.Target $e.Note; $x = $script:CleanCatalog[$script:CleanCatalog.Count - 1]; $x.Id = "shortcut/$($e.Target)"; $x.Show = $true }
    $e = @(Get-EmptyFolders); if ($e) { Add-Clean 'Leftovers in the registry' emptydir 'Empty program folders' $e "$(Format-Count $e.Count 'folder') without a single file"; $script:CleanCatalog[$script:CleanCatalog.Count - 1].Show = $true }
    $e = @(Get-OrphanInstallers); if ($e) { Add-Clean 'Leftovers in the registry' msi 'Leftover installer files' @($e | ForEach-Object FullName) "$(Format-Count $e.Count 'file') no installed program uses; frees space once you empty the Recycle Bin"; $x = $script:CleanCatalog[$script:CleanCatalog.Count - 1]; $x.Size = [long]($e | Measure-Object Length -Sum).Sum; $x.Show = $true }
    $script:CleanItems = @($script:CleanCatalog | Where-Object Show)
}
function Invoke-Clean($Items, [scriptblock]$Report) {
    $freed = [long]0; $done = @(); $bad = @(); $script:LeftoverSaved = $false
    foreach ($i in $Items) {
        & $Report $i.Name
        $open = if ($i.Running.Count) { Get-OpenApps $i }
        if ($open) { $bad += "$($i.Name): skipped because $($open -join ', ') is running. Close it and try again."; continue }
        try {
            switch ($i.Kind) {
                'files'    { $freed += Remove-JunkFiles $i.Targets }
                'winclean' { $freed += Invoke-DiskCleanup $i.Targets -Purge }
                'delivery' { [void](Delete-DeliveryOptimizationCache -Force); $freed += $i.Size }
                'bin'      { Clear-RecycleBin -Force -ErrorAction Stop; $freed += $i.Size }
                'cleanup'  { $c = Wait-Program dism.exe '/Online /Cleanup-Image /StartComponentCleanup'; if ($c -notin 0, 3010) { throw "DISM stopped with code $c" } }
                'recent'   { $freed += Remove-JunkFiles "$env:APPDATA\Microsoft\Windows\Recent|*.lnk|0|flat"; foreach ($k in $i.Targets) { if (Test-Path -LiteralPath $k) { Remove-Item -LiteralPath $k -Recurse -Force } } }
                'startup'  { Set-StartupEntry $i.Targets[0] $false }
                'startask' { Set-StartupTask $i.Targets[0] $false }
                'oldrestore' { $done += Remove-OldRestorePoints }
                'leftover' { Remove-Leftover $i.Targets[0]; $script:LeftoverSaved = $true }
                'shortcut' { if ([IO.Path]::GetExtension($i.Targets[0]) -eq '.lnk') { Move-ToBin $i.Targets[0] } }
                'emptydir' { $n = 0; foreach ($d in $i.Targets) { try { Remove-EmptyTree $d } catch { $n++ } }; if ($n) { throw "$(Format-Count $n 'folder') could not be deleted" } }
                'msi'      { $still = @(Get-OrphanInstallers | ForEach-Object FullName); foreach ($f in $i.Targets) { if ($f -in $still) { Move-ToBin $f } }; $done += 'Installer files are in the Recycle Bin. Empty it to free the space.' }
                'tool'     { $done += @(Invoke-Tool $i.Targets[0]) }
            }
        } catch { $bad += "$($i.Name): $($_.Exception.Message)" }
    }
    if ($script:LeftoverSaved) { $done += "Backups of removed registry entries are in $($script:DataDir). Double-click one to put it back." }
    [pscustomobject]@{ Freed = $freed; Done = $done; Failed = $bad }
}

# ---- Window
$script:Look = @{
    dark  = @{ Bg = '#191C22'; Side = '#13161B'; Card = '#22262E'; Hover = '#2B303A'; Line = '#343A46'; Text = '#F2F4F8'; Muted = '#A9B1BF'; Accent = '#4CC2B0'; AccentHover = '#6AD3C3'; OnAccent = '#06231F'; Warn = '#F2B457' }
    light = @{ Bg = '#F7F8FA'; Side = '#ECEFF3'; Card = '#FFFFFF'; Hover = '#EEF2F6'; Line = '#D5DAE2'; Text = '#1A1D23'; Muted = '#566070'; Accent = '#0B7A6B'; AccentHover = '#096558'; OnAccent = '#FFFFFF'; Warn = '#8F5200' }
}
$script:Xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
  Title="Bori3Design WinUltimate Utility" Width="1040" Height="780" MinWidth="820" MinHeight="560" WindowStartupLocation="CenterScreen" Background="{DynamicResource Bg}" Foreground="{DynamicResource Text}"
  FontFamily="Segoe UI Variable Text, Segoe UI" FontSize="14" UseLayoutRounding="True" TextOptions.TextFormattingMode="Display">
  <Window.Resources>
    <Style x:Key="Icon" TargetType="TextBlock"><Setter Property="FontFamily" Value="Segoe Fluent Icons, Segoe MDL2 Assets"/><Setter Property="FontSize" Value="17"/><Setter Property="VerticalAlignment" Value="Center"/></Style>
    <Style x:Key="Focus"><Setter Property="Control.Template"><Setter.Value><ControlTemplate><Rectangle Margin="-2" RadiusX="7" RadiusY="7" Stroke="{DynamicResource Text}" StrokeThickness="2"/></ControlTemplate></Setter.Value></Setter></Style>
    <Style TargetType="Button">
      <Setter Property="Foreground" Value="{DynamicResource Text}"/><Setter Property="Background" Value="{DynamicResource Card}"/><Setter Property="BorderBrush" Value="{DynamicResource Line}"/><Setter Property="Padding" Value="16,8"/><Setter Property="Cursor" Value="Hand"/><Setter Property="FocusVisualStyle" Value="{StaticResource Focus}"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button">
        <Border x:Name="b" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="1" CornerRadius="6" Padding="{TemplateBinding Padding}"><ContentPresenter HorizontalAlignment="{TemplateBinding HorizontalContentAlignment}" VerticalAlignment="Center"/></Border>
        <ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="{DynamicResource Hover}"/></Trigger><Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.45"/></Trigger></ControlTemplate.Triggers>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style x:Key="Main" TargetType="Button">
      <Setter Property="Foreground" Value="{DynamicResource OnAccent}"/><Setter Property="FontWeight" Value="SemiBold"/><Setter Property="Padding" Value="22,9"/><Setter Property="Cursor" Value="Hand"/><Setter Property="FocusVisualStyle" Value="{StaticResource Focus}"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button">
        <Border x:Name="b" Background="{DynamicResource Accent}" CornerRadius="6" Padding="{TemplateBinding Padding}"><ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
        <ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="{DynamicResource AccentHover}"/></Trigger><Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.4"/></Trigger></ControlTemplate.Triggers>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style x:Key="Link" TargetType="Button">
      <Setter Property="Foreground" Value="{DynamicResource Accent}"/><Setter Property="Padding" Value="8,6"/><Setter Property="Cursor" Value="Hand"/><Setter Property="FocusVisualStyle" Value="{StaticResource Focus}"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button"><Border x:Name="b" Background="Transparent" CornerRadius="6" Padding="{TemplateBinding Padding}"><ContentPresenter VerticalAlignment="Center"/></Border>
        <ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="{DynamicResource Hover}"/></Trigger><Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.45"/></Trigger></ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style x:Key="Nav" TargetType="RadioButton">
      <Setter Property="Foreground" Value="{DynamicResource Text}"/><Setter Property="Cursor" Value="Hand"/><Setter Property="GroupName" Value="Nav"/><Setter Property="Margin" Value="0,1"/><Setter Property="FocusVisualStyle" Value="{StaticResource Focus}"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="RadioButton">
        <Border x:Name="b" Background="Transparent" CornerRadius="6" Padding="0,9,10,9"><DockPanel>
          <Rectangle x:Name="bar" DockPanel.Dock="Left" Width="3" RadiusX="1.5" RadiusY="1.5" Fill="Transparent" Margin="0,1,10,1"/>
          <TextBlock DockPanel.Dock="Left" Style="{StaticResource Icon}" Text="{TemplateBinding Tag}" Margin="0,0,12,0"/><ContentPresenter VerticalAlignment="Center"/></DockPanel></Border>
        <ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="{DynamicResource Hover}"/></Trigger>
          <Trigger Property="IsChecked" Value="True"><Setter TargetName="b" Property="Background" Value="{DynamicResource Card}"/><Setter TargetName="bar" Property="Fill" Value="{DynamicResource Accent}"/><Setter Property="FontWeight" Value="SemiBold"/></Trigger></ControlTemplate.Triggers>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style x:Key="Chip" TargetType="RadioButton">
      <Setter Property="Foreground" Value="{DynamicResource Text}"/><Setter Property="Cursor" Value="Hand"/><Setter Property="GroupName" Value="Topic"/><Setter Property="Margin" Value="0,0,6,6"/><Setter Property="FontSize" Value="13"/><Setter Property="FocusVisualStyle" Value="{StaticResource Focus}"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="RadioButton">
        <Border x:Name="b" Background="{DynamicResource Card}" BorderBrush="{DynamicResource Line}" BorderThickness="1" CornerRadius="13" Padding="11,4"><ContentPresenter VerticalAlignment="Center"/></Border>
        <ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="{DynamicResource Hover}"/></Trigger>
          <Trigger Property="IsChecked" Value="True"><Setter TargetName="b" Property="Background" Value="{DynamicResource Accent}"/><Setter TargetName="b" Property="BorderBrush" Value="{DynamicResource Accent}"/><Setter Property="Foreground" Value="{DynamicResource OnAccent}"/></Trigger></ControlTemplate.Triggers>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style TargetType="CheckBox">
      <Setter Property="Cursor" Value="Hand"/><Setter Property="FocusVisualStyle" Value="{StaticResource Focus}"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="CheckBox">
        <Border x:Name="b" Width="20" Height="20" CornerRadius="4" BorderThickness="1.5" BorderBrush="{DynamicResource Muted}" Background="Transparent"><TextBlock x:Name="t" Style="{StaticResource Icon}" Text="&#xE73E;" FontSize="13" HorizontalAlignment="Center" Foreground="{DynamicResource OnAccent}" Visibility="Hidden"/></Border>
        <ControlTemplate.Triggers><Trigger Property="IsChecked" Value="True"><Setter TargetName="b" Property="Background" Value="{DynamicResource Accent}"/><Setter TargetName="b" Property="BorderBrush" Value="{DynamicResource Accent}"/><Setter TargetName="t" Property="Visibility" Value="Visible"/></Trigger></ControlTemplate.Triggers>
      </ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style TargetType="ScrollBar"><Setter Property="Width" Value="12"/><Setter Property="Background" Value="Transparent"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ScrollBar"><Grid Background="Transparent"><Track x:Name="PART_Track" IsDirectionReversed="True"><Track.Thumb><Thumb><Thumb.Template><ControlTemplate TargetType="Thumb"><Border Background="{DynamicResource Muted}" Opacity="0.6" CornerRadius="3" Margin="3,2"/></ControlTemplate></Thumb.Template></Thumb></Track.Thumb></Track></Grid></ControlTemplate></Setter.Value></Setter></Style>
    <Style x:Key="Row" TargetType="ListBoxItem">
      <Setter Property="HorizontalContentAlignment" Value="Stretch"/><Setter Property="Margin" Value="0,0,8,0"/><Setter Property="FocusVisualStyle" Value="{StaticResource Focus}"/><Setter Property="AutomationProperties.Name" Value="{Binding Name}"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ListBoxItem"><Border x:Name="b" Background="Transparent" CornerRadius="6" Padding="12,9"><ContentPresenter/></Border>
        <ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="{DynamicResource Hover}"/></Trigger><Trigger Property="IsSelected" Value="True"><Setter TargetName="b" Property="Background" Value="{DynamicResource Card}"/></Trigger></ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style TargetType="ListBox"><Setter Property="Background" Value="Transparent"/><Setter Property="BorderThickness" Value="0"/><Setter Property="Foreground" Value="{DynamicResource Text}"/><Setter Property="ScrollViewer.HorizontalScrollBarVisibility" Value="Disabled"/><Setter Property="ScrollViewer.CanContentScroll" Value="True"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ListBox"><ScrollViewer Focusable="False"><ItemsPresenter/></ScrollViewer></ControlTemplate></Setter.Value></Setter></Style>
    <Style TargetType="ProgressBar"><Setter Property="Height" Value="4"/><Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ProgressBar"><Grid><Border x:Name="PART_Track" Background="{DynamicResource Line}" CornerRadius="2"/><Border x:Name="PART_Indicator" Background="{DynamicResource Accent}" CornerRadius="2" HorizontalAlignment="Left"/></Grid></ControlTemplate></Setter.Value></Setter></Style>
    <Style x:Key="CardBox" TargetType="Border"><Setter Property="Background" Value="{DynamicResource Card}"/><Setter Property="CornerRadius" Value="8"/><Setter Property="Padding" Value="20"/><Setter Property="Margin" Value="0,0,0,12"/></Style>
  </Window.Resources>
  <Grid>
    <Grid x:Name="Body"><Grid.ColumnDefinitions><ColumnDefinition Width="212"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
      <Border Background="{DynamicResource Side}" Padding="10,16"><DockPanel>
        <RadioButton x:Name="NavSettings" DockPanel.Dock="Bottom" Style="{StaticResource Nav}" Tag="&#xE713;" Content="Settings"/>
        <StackPanel>
          <StackPanel Margin="13,0,0,16"><TextBlock Text="WinUltimate" FontSize="19" FontWeight="SemiBold"/><TextBlock Text="Utility by Bori3Design" FontSize="12" Foreground="{DynamicResource Muted}"/></StackPanel>
          <RadioButton x:Name="NavHome" Style="{StaticResource Nav}" Tag="&#xE80F;" Content="Home"/>
          <RadioButton x:Name="NavClean" Style="{StaticResource Nav}" Tag="&#xE74D;" Content="Clean up"/>
          <RadioButton x:Name="NavStrip" Style="{StaticResource Nav}" Tag="&#xE9E9;" Content="Remove and tweak"/>
          <RadioButton x:Name="NavBack" Style="{StaticResource Nav}" Tag="&#xE7A7;" Content="Add back"/>
          <RadioButton x:Name="NavInstall" Style="{StaticResource Nav}" Tag="&#xE896;" Content="Install programs"/>
          <RadioButton x:Name="NavPrograms" Style="{StaticResource Nav}" Tag="&#xE71D;" Content="Uninstall programs"/>
          <RadioButton x:Name="NavSpace" Style="{StaticResource Nav}" Tag="&#xEDA2;" Content="Disk space"/>
          <RadioButton x:Name="NavTools" Style="{StaticResource Nav}" Tag="&#xE90F;" Content="Check and repair"/>
        </StackPanel></DockPanel></Border>
      <Grid Grid.Column="1"><Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="*"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
        <StackPanel Margin="28,20,28,12">
          <DockPanel><TextBlock x:Name="Big" DockPanel.Dock="Right" FontSize="26" FontWeight="SemiBold" Foreground="{DynamicResource Accent}" VerticalAlignment="Center"/><TextBlock x:Name="Title" FontSize="26" FontWeight="SemiBold"/></DockPanel>
          <TextBlock x:Name="Intro" Foreground="{DynamicResource Muted}" TextWrapping="Wrap" Margin="0,4,0,0"/>
          <ProgressBar x:Name="Progress" Margin="0,12,0,0" Maximum="100" Visibility="Hidden"/>
          <Button x:Name="Stop" HorizontalAlignment="Left" Margin="0,10,0,0" Visibility="Collapsed"/>
        </StackPanel>
        <Grid x:Name="ListPage" Grid.Row="1" Margin="28,0,20,0" Visibility="Collapsed"><Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="*"/></Grid.RowDefinitions><Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
          <StackPanel Grid.ColumnSpan="2"><Border Background="{DynamicResource Card}" BorderBrush="{DynamicResource Line}" BorderThickness="1" CornerRadius="6" Margin="0,0,8,10"><DockPanel>
            <TextBlock DockPanel.Dock="Left" Style="{StaticResource Icon}" Text="&#xE721;" FontSize="14" Margin="12,0,0,0" Foreground="{DynamicResource Muted}"/>
            <Grid><TextBlock x:Name="SearchHint" Text="Search this page" Margin="10,8" Foreground="{DynamicResource Muted}" IsHitTestVisible="False"/>
            <TextBox x:Name="Search" Background="Transparent" BorderThickness="0" Foreground="{DynamicResource Text}" CaretBrush="{DynamicResource Text}" Padding="8" AutomationProperties.Name="Search this page"/></Grid></DockPanel></Border><WrapPanel x:Name="Topics" Margin="0,0,8,4" Visibility="Collapsed"/></StackPanel>
          <ListBox x:Name="List" Grid.Row="1" ItemContainerStyle="{StaticResource Row}" VirtualizingPanel.IsVirtualizingWhenGrouping="True" VirtualizingPanel.ScrollUnit="Pixel">
            <ListBox.GroupStyle><GroupStyle><GroupStyle.ContainerStyle><Style TargetType="GroupItem"><Setter Property="Template"><Setter.Value><ControlTemplate TargetType="GroupItem"><StackPanel Margin="0,0,0,14">
              <DockPanel Margin="12,6,20,4"><StackPanel><TextBlock Text="{Binding Name.Title}" FontWeight="SemiBold" FontSize="16"/><TextBlock Text="{Binding Name.Text}" Foreground="{DynamicResource Muted}" FontSize="13" TextWrapping="Wrap"/></StackPanel></DockPanel>
              <ItemsPresenter/></StackPanel></ControlTemplate></Setter.Value></Setter></Style></GroupStyle.ContainerStyle></GroupStyle></ListBox.GroupStyle>
            <ListBox.ItemTemplate><DataTemplate><DockPanel>
              <CheckBox x:Name="Tick" DockPanel.Dock="Left" IsChecked="{Binding On}" Margin="0,0,14,0" VerticalAlignment="Center" Focusable="False" AutomationProperties.Name="{Binding Name}"/>
              <TextBlock x:Name="ToolIcon" DockPanel.Dock="Left" Style="{StaticResource Icon}" Text="{Binding Icon}" Margin="0,0,14,0" Foreground="{DynamicResource Accent}" Visibility="Collapsed"/>
              <TextBlock x:Name="Side" DockPanel.Dock="Right" Text="{Binding Right}" VerticalAlignment="Center" Margin="12,0,0,0" Foreground="{DynamicResource Muted}"/>
              <StackPanel VerticalAlignment="Center"><TextBlock Text="{Binding Name}" TextWrapping="Wrap"/><TextBlock Text="{Binding Note}" Foreground="{DynamicResource Muted}" FontSize="13" TextWrapping="Wrap"/><ProgressBar x:Name="Part" Value="{Binding Share, Mode=OneWay}" Maximum="100" Margin="0,5,0,0" Visibility="Collapsed"/></StackPanel></DockPanel>
              <DataTemplate.Triggers><DataTrigger Binding="{Binding HasShare}" Value="True"><Setter TargetName="Part" Property="Visibility" Value="Visible"/></DataTrigger><DataTrigger Binding="{Binding IsTool}" Value="True"><Setter TargetName="Tick" Property="Visibility" Value="Collapsed"/><Setter TargetName="ToolIcon" Property="Visibility" Value="Visible"/></DataTrigger><DataTrigger Binding="{Binding Warn}" Value="True"><Setter TargetName="Side" Property="Foreground" Value="{DynamicResource Warn}"/></DataTrigger></DataTemplate.Triggers></DataTemplate></ListBox.ItemTemplate>
          </ListBox>
          <TextBlock x:Name="Empty" Grid.Row="1" HorizontalAlignment="Center" Margin="0,60" Foreground="{DynamicResource Muted}" Visibility="Collapsed"/>
          <Border x:Name="Detail" Grid.Row="1" Grid.Column="1" Width="290" Background="{DynamicResource Card}" CornerRadius="8" Padding="16" Margin="8,0,8,0" Visibility="Collapsed"><DockPanel>
            <DockPanel DockPanel.Dock="Top"><Button x:Name="DetailClose" DockPanel.Dock="Right" Style="{StaticResource Link}" VerticalAlignment="Top" AutomationProperties.Name="Close details"><TextBlock Style="{StaticResource Icon}" Text="&#xE711;" FontSize="12"/></Button><TextBlock x:Name="DetailName" FontSize="17" FontWeight="SemiBold" TextWrapping="Wrap"/></DockPanel>
            <TextBlock x:Name="DetailText" DockPanel.Dock="Top" Foreground="{DynamicResource Muted}" TextWrapping="Wrap" Margin="0,8,0,0"/>
            <TextBlock x:Name="DetailUndo" DockPanel.Dock="Top" TextWrapping="Wrap" Margin="0,8,0,0"/>
            <Button x:Name="DetailRun" DockPanel.Dock="Bottom" Margin="0,12,0,0"/>
            <TextBlock x:Name="DetailHead" DockPanel.Dock="Top" FontWeight="SemiBold" Margin="0,16,0,6"/>
            <ListBox x:Name="DetailList" FontSize="12" Foreground="{DynamicResource Muted}" Focusable="False"><ListBox.ItemTemplate><DataTemplate><TextBlock Text="{Binding}" TextWrapping="Wrap" Margin="0,0,4,4"/></DataTemplate></ListBox.ItemTemplate><ListBox.ItemContainerStyle><Style TargetType="ListBoxItem"><Setter Property="Focusable" Value="False"/><Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ListBoxItem"><ContentPresenter/></ControlTemplate></Setter.Value></Setter></Style></ListBox.ItemContainerStyle></ListBox>
          </DockPanel></Border>
        </Grid>
        <ScrollViewer x:Name="HomePage" Grid.Row="1" VerticalScrollBarVisibility="Auto" Focusable="False"><StackPanel Margin="28,0,28,12">
          <Border Background="{DynamicResource Card}" BorderBrush="{DynamicResource Line}" BorderThickness="1" CornerRadius="6" Margin="0,0,0,12"><DockPanel>
            <TextBlock DockPanel.Dock="Left" Style="{StaticResource Icon}" Text="&#xE721;" FontSize="14" Margin="12,0,0,0" Foreground="{DynamicResource Muted}"/>
            <Button x:Name="FindGo" DockPanel.Dock="Right" Style="{StaticResource Link}" Content="Search"/>
            <Grid><TextBlock x:Name="FindHint" Text="Search everything in this app" Margin="10,8" Foreground="{DynamicResource Muted}" IsHitTestVisible="False"/>
            <TextBox x:Name="FindBox" Background="Transparent" BorderThickness="0" Foreground="{DynamicResource Text}" CaretBrush="{DynamicResource Text}" Padding="8" AutomationProperties.Name="Search everything in this app"/></Grid></DockPanel></Border>
          <Border x:Name="CameBack" Style="{StaticResource CardBox}" Visibility="Collapsed"><DockPanel><Button x:Name="GoAgain" DockPanel.Dock="Right" VerticalAlignment="Center" Margin="16,0,0,0" Content="See and reapply"/>
            <StackPanel><TextBlock x:Name="CameBackText" FontSize="20" FontWeight="SemiBold" TextWrapping="Wrap"/><TextBlock Text="A Windows update or another program changed them back. Look at the list before you apply." Foreground="{DynamicResource Muted}" TextWrapping="Wrap" Margin="0,4,0,0"/></StackPanel></DockPanel></Border>
          <Border Style="{StaticResource CardBox}"><DockPanel><StackPanel DockPanel.Dock="Right" VerticalAlignment="Center" Margin="16,0,0,0"><Button x:Name="GoQuick" Style="{StaticResource Main}" Content="Quick clean"/></StackPanel>
            <StackPanel><TextBlock x:Name="HomeClean" FontSize="20" FontWeight="SemiBold" TextWrapping="Wrap"/><TextBlock x:Name="HomeCleanText" Foreground="{DynamicResource Muted}" TextWrapping="Wrap" Margin="0,4,0,8"/><Button x:Name="GoClean" Style="{StaticResource Link}" HorizontalAlignment="Left" Margin="-8,0,0,0" Content="See everything that can be cleaned"/></StackPanel></DockPanel></Border>
          <Border Style="{StaticResource CardBox}"><DockPanel><Button x:Name="GoStrip" DockPanel.Dock="Right" VerticalAlignment="Center" Margin="16,0,0,0" Content="Choose what to remove"/>
            <StackPanel><TextBlock x:Name="HomeStrip" FontSize="20" FontWeight="SemiBold" TextWrapping="Wrap"/><TextBlock Text="Apps, ads and background features Windows does not need. You pick, and can add them back." Foreground="{DynamicResource Muted}" TextWrapping="Wrap" Margin="0,4,0,0"/></StackPanel></DockPanel></Border>
          <Border Style="{StaticResource CardBox}"><DockPanel><Button x:Name="GoSetup" DockPanel.Dock="Right" VerticalAlignment="Center" Margin="16,0,0,0" Content="Choose a setup"/>
            <StackPanel><TextBlock Text="Ready-made setups" FontSize="20" FontWeight="SemiBold"/><TextBlock Text="For gaming, privacy, work or a light laptop. It only selects options, so you can look before you apply." Foreground="{DynamicResource Muted}" TextWrapping="Wrap" Margin="0,4,0,0"/></StackPanel></DockPanel></Border>
          <Border Style="{StaticResource CardBox}"><DockPanel><Button x:Name="GoBack" DockPanel.Dock="Right" VerticalAlignment="Center" Margin="16,0,0,0" Content="Add something back"/>
            <StackPanel><TextBlock Text="Missing something?" FontSize="20" FontWeight="SemiBold"/><TextBlock Text="Reinstall apps and turn features on again, even if another tool removed them." Foreground="{DynamicResource Muted}" TextWrapping="Wrap" Margin="0,4,0,0"/></StackPanel></DockPanel></Border>
          <Border x:Name="Compare" Style="{StaticResource CardBox}" Visibility="Collapsed"><StackPanel><DockPanel><Button x:Name="CompareNew" DockPanel.Dock="Right" Style="{StaticResource Link}" VerticalAlignment="Top" Content="Start over"/><TextBlock Text="Before and after" FontSize="20" FontWeight="SemiBold"/></DockPanel>
            <TextBlock x:Name="CompareText" Foreground="{DynamicResource Muted}" TextWrapping="Wrap" Margin="0,4,0,8"/><StackPanel x:Name="CompareList"/></StackPanel></Border>
          <TextBlock Text="This PC" FontSize="16" FontWeight="SemiBold" Margin="0,8,0,8"/><StackPanel x:Name="HomeStats"/>
        </StackPanel></ScrollViewer>
        <ScrollViewer x:Name="SettingsPage" Grid.Row="1" VerticalScrollBarVisibility="Auto" Focusable="False" Visibility="Collapsed"><StackPanel Margin="28,0,28,12">
          <Border Style="{StaticResource CardBox}"><DockPanel><Button x:Name="SetDaily" DockPanel.Dock="Right" VerticalAlignment="Center" Margin="16,0,0,0"/><StackPanel><TextBlock Text="Clean every day" FontSize="16" FontWeight="SemiBold"/><TextBlock x:Name="SetDailyText" Foreground="{DynamicResource Muted}" TextWrapping="Wrap"/></StackPanel></DockPanel></Border>
          <Border Style="{StaticResource CardBox}"><DockPanel><Button x:Name="SetLanguage" DockPanel.Dock="Right" VerticalAlignment="Center" Margin="16,0,0,0" Content="Change"/><StackPanel><TextBlock Text="Language" FontSize="16" FontWeight="SemiBold"/><TextBlock x:Name="LanguageText" Foreground="{DynamicResource Muted}" TextWrapping="Wrap"/></StackPanel></DockPanel></Border>
          <Border Style="{StaticResource CardBox}"><DockPanel><Button x:Name="GetNew" DockPanel.Dock="Right" VerticalAlignment="Center" Margin="16,0,0,0" Content="Check now"/><StackPanel><TextBlock Text="New version" FontSize="16" FontWeight="SemiBold"/><TextBlock x:Name="GetNewText" Foreground="{DynamicResource Muted}" TextWrapping="Wrap"/></StackPanel></DockPanel></Border>
          <Border Style="{StaticResource CardBox}"><DockPanel><StackPanel DockPanel.Dock="Right" Orientation="Horizontal" VerticalAlignment="Center" Margin="16,0,0,0"><Button x:Name="ChoiceLoad" Content="Open a file" Margin="0,0,10,0"/><Button x:Name="ChoiceSave" Content="Save to a file"/></StackPanel><StackPanel><TextBlock Text="My choices" FontSize="16" FontWeight="SemiBold"/><TextBlock x:Name="ChoiceText" Foreground="{DynamicResource Muted}" TextWrapping="Wrap"/></StackPanel></DockPanel></Border>
          <Border Style="{StaticResource CardBox}"><StackPanel><DockPanel><Button x:Name="KeepAdd" DockPanel.Dock="Right" Margin="16,0,0,0" Content="Add a folder"/><StackPanel><TextBlock Text="Folders to never clean" FontSize="16" FontWeight="SemiBold"/><TextBlock Text="Nothing inside these is ever deleted, whatever you tick." Foreground="{DynamicResource Muted}" TextWrapping="Wrap"/></StackPanel></DockPanel><StackPanel x:Name="KeepList" Margin="0,8,0,0"/></StackPanel></Border>
          <Border Style="{StaticResource CardBox}"><DockPanel><Button x:Name="GetRules" DockPanel.Dock="Right" VerticalAlignment="Center" Margin="16,0,0,0"/><StackPanel><TextBlock Text="Rules for more apps" FontSize="16" FontWeight="SemiBold"/><TextBlock x:Name="GetRulesText" Foreground="{DynamicResource Muted}" TextWrapping="Wrap"/></StackPanel></DockPanel></Border>
          <Border Style="{StaticResource CardBox}"><StackPanel><TextBlock Text="What was done" FontSize="16" FontWeight="SemiBold"/><StackPanel x:Name="HistoryList" Margin="0,6,0,0"/></StackPanel></Border>
        </StackPanel></ScrollViewer>
        <Border x:Name="Bar" Grid.Row="2" BorderBrush="{DynamicResource Line}" BorderThickness="0,1,0,0" Padding="28,12" Visibility="Collapsed"><DockPanel>
          <Button x:Name="Run" DockPanel.Dock="Right" Style="{StaticResource Main}"/><Button x:Name="UndoAll" DockPanel.Dock="Right" Margin="0,0,10,0" Content="Undo everything"/>
          <Button x:Name="SpaceUp" DockPanel.Dock="Left" Content="Up one level" Margin="0,0,16,0" Visibility="Collapsed"/>
          <Button x:Name="Pick" DockPanel.Dock="Left" Style="{StaticResource Link}" Margin="-8,0,4,0" Content="Select recommended"/><Button x:Name="Extra" DockPanel.Dock="Left" Style="{StaticResource Link}" Margin="-8,0,4,0" Visibility="Collapsed"/><Button x:Name="ListOpen" DockPanel.Dock="Left" Style="{StaticResource Link}" Margin="-8,0,0,0" Content="Open a list" Visibility="Collapsed"/><Button x:Name="ListSave" DockPanel.Dock="Left" Style="{StaticResource Link}" Content="Save a list" Visibility="Collapsed"/><Button x:Name="Clear" DockPanel.Dock="Left" Style="{StaticResource Link}" Content="Clear"/>
          <TextBlock x:Name="Count" VerticalAlignment="Center" Margin="12,0" Foreground="{DynamicResource Muted}" TextTrimming="CharacterEllipsis"/></DockPanel></Border>
      </Grid>
    </Grid>
    <Grid x:Name="Dialog" Visibility="Collapsed" Background="#99000000" KeyboardNavigation.TabNavigation="Cycle"><Border Background="{DynamicResource Bg}" BorderBrush="{DynamicResource Line}" BorderThickness="1" CornerRadius="10" Padding="24" Width="520" MaxHeight="560" HorizontalAlignment="Center" VerticalAlignment="Center"><DockPanel>
      <TextBlock x:Name="AskTitle" DockPanel.Dock="Top" FontSize="20" FontWeight="SemiBold" TextWrapping="Wrap"/>
      <StackPanel DockPanel.Dock="Bottom" Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,20,0,0"><Button x:Name="AskNo" Margin="0,0,10,0"/><Button x:Name="AskYes" Style="{StaticResource Main}"/></StackPanel>
      <TextBlock x:Name="AskNote" DockPanel.Dock="Bottom" TextWrapping="Wrap" Margin="0,12,0,0"/>
      <ScrollViewer VerticalScrollBarVisibility="Auto" Margin="0,10,0,0" Focusable="False"><StackPanel><TextBlock x:Name="AskText" Foreground="{DynamicResource Muted}" TextWrapping="Wrap"/><StackPanel x:Name="AskOptions" Margin="2,6,0,2"/></StackPanel></ScrollViewer></DockPanel></Border></Grid>
  </Grid>
</Window>
'@

$script:Sections = [ordered]@{
    'Everyday cleaning'         = 'Everyday cleaning|Old leftovers only. Safe to run as often as you like.'
    'Frees more space'          = 'Frees more space|Programs and Windows make these files again when they need them.'
    'More apps'                 = 'More apps|Community rules for programs you have. Click one to see its files first.'
    'Startup programs'          = 'Starts with Windows|Turn off what you do not need right away. The program itself stays.'
    'Startup off'               = 'Turned off at startup|These no longer start with Windows. The programs are still there.'
    'Leftovers in the registry' = 'Leftovers of removed programs|Only things whose program is gone. Files go to the Recycle Bin, registry entries are backed up first.'
    'Privacy'                   = 'Privacy|Never selected for you. Clearing cookies signs you out of websites.'
    'Recommended'               = 'Safe for almost everyone|Ads, tracking and apps few people use.'
    'Deep'                      = 'Goes further|Removes features some people do use. Read each line.'
    'You decide'                = 'Depends on what you use|Only pick things you know you will not miss.'
    'Other services'            = 'Programs working in the background|Updaters and helpers that start with Windows. From the next restart they wait until a program needs them.'
    'Speed and feel'            = 'Speed and comfort|Nothing is removed. These change how Windows behaves.'
    'Desktop and files'         = 'Desktop, files and taskbar|Nothing is removed. Pick what you like.'
    'Right-click menu'          = 'Right-click menu|Hides entries programs added. The programs themselves keep working. Sign out to see it.'
    'Stronger security'         = 'Makes this PC safer|Extra protection Windows has but does not always turn on.'
    'Weakens security'          = 'Lowers your security|Can raise FPS a little, but makes this PC easier to attack.'
    'Apps'                      = 'Apps|Downloaded from Microsoft again.'
    'Windows features'          = 'Windows features|Extra parts Windows can add.'
    'Turned off by another tool' = 'Turned off by another tool|Windows normally has these on.'
    'Settings and services'     = 'Settings and services|Puts back your old setting, or the Windows default.'
    'Left behind'               = 'Left behind by what you uninstalled|Look inside before you tick a folder. Folders go to the Recycle Bin.'
    'Installed programs'        = 'Installed programs|Each one opens its own uninstaller, one after another.'
    'Store apps'                = 'Apps from the Microsoft Store|Removed at once. Data inside the app is lost.'
    'Needed by others'          = 'Drivers and helper parts|Other programs, games or your hardware need these. Leave them unless you are sure.'
    'Unused drivers'            = 'Drivers no device uses|For hardware this PC does not have now, or older versions. A copy is saved first.'
    'Get Browsers' = 'Browsers|'
    'Get Chat and mail' = 'Chat and mail|'
    'Get Games' = 'Games|'
    'Get Music, video and pictures' = 'Music, video and pictures|'
    'Get Documents' = 'Documents|'
    'Get Handy tools' = 'Handy tools|'
    'Get For developers' = 'For developers|'
    'Get Needed by games and programs' = 'Needed by games and programs|'
    'Updates ready'             = 'New versions|Through winget. Each program is updated by its own installer.'
    'Access webcam'             = 'Camera|Click a line to allow or block it.'
    'Access microphone'         = 'Microphone|Click a line to allow or block it.'
    'Access location'           = 'Location|Click a line to allow or block it.'
    'Points'                    = 'Restore points|Windows goes back to one of these when something breaks. Your own files are not part of them.'
    'Find Strip'                = 'Remove and tweak|'
    'Find Clean'                = 'Clean up|'
    'Find Back'                 = 'Add back|'
    'Find Tools'                = 'Check and repair|'
    'Find Install'              = 'Install programs|'
    'Find Programs'             = 'Uninstall programs|'
    'Space'                     = 'Drives|'
    'Fix'                       = 'Fix a problem|Only run these when something does not work.'
    'Look'                      = 'Check this PC|These only look, except the virus scan, which also removes threats.'
    'Care'                      = 'Maintain|Useful from time to time.'
    'Image'                     = 'Windows setup files|For experts. Work with install.wim, install.esd and similar files.'
    'Checks and repair'         = 'Tools|'
}
$script:ToolIcons = @{ report = 0xE9D9; smooth = 0xEC4A; startup = 0xE7E8; duplicates = 0xE8C8; scan = 0xE83D; trim = 0xEDA2; disk = 0xEC4E; repair = 0xE90F; apps = 0xE777; dns = 0xE774; internet = 0xE701; update = 0xE895; extensions = 0xEA86; icons = 0xE8B9; store = 0xE719; dnsserver = 0xE968; drivers = 0xE74E; uninstall = 0xE71D; drives = 0xEB51; driversback = 0xE896; removeupdate = 0xE7A7; features = 0xE74C; hosts = 0xE70F; compact = 0xE73F; backupwin = 0xE8F7; wimlook = 0xE7B8; wimopen = 0xE838; wimclose = 0xE711; wimconvert = 0xE8AB; wimsplit = 0xE8C6; access = 0xE72E; points = 0xE81C; shred = 0xE75C }

# The catalog names the thing itself ("Location"). On screen it should say what will happen.
function Get-Label($Item) {
    if ($Item.Kind -eq 'bgsvc') { return "Start $($Item.Name) only when needed" }
    if ($Item.Level -in 'Speed and feel', 'Desktop and files', 'Stronger security' -or $Item.Kind -notin 'app', 'svc', 'task', 'reg', 'feature', 'capability', 'hibernate', 'reserved', 'cleanup') { return $Item.Name }
    $verb = if ($Item.Kind -in 'app', 'feature', 'capability') { 'Remove' } elseif ($Item.Kind -eq 'cleanup') { 'Delete' } else { 'Turn off' }
    $name = $Item.Name
    $keep = if ($Item.Kind -eq 'app') { '^(?!(Old|Bundled|Store|Extra) )' } else { '^(Windows|Copilot|OneDrive|Brave|Chrome|Edge|Xbox|HP|OMEN|PC|Office|Clipchamp|Microsoft|Game Bar|Phone Link|DirectX|NVIDIA|Bing|Wi-Fi|Cortana|AI)\b' }
    if ($name -cnotmatch $keep -and $name -cmatch '^[A-Z][a-z]') { $name = $name.Substring(0, 1).ToLower() + $name.Substring(1) }
    "$verb $name"
}
# Filter buttons above the list. An option can be under more than one.
$script:Topics = [ordered]@{
    'Apps'                 = '^(app|addapp|addprogram|store) '
    'Ads and tracking'     = '\b[Aa]ds?\b|promo|telemetry|tracking|[Dd]iagnostic|personalis|Tips|banners|nags|[Ff]eedback|[Cc]rash reports|usage reporting|history|[Rr]ewards|Web results|come out|coming back|most used'
    'AI'                   = '\bAI\b|Copilot|Recall|Speech model'
    'Updates'              = '[Uu]pdat(e|es|ing|er|ers)\b|Insider'
    'Games and speed'      = '[Gg]am(e|es|ing)\b|\bFPS\b|faster|sooner|[Pp]ower plan|power saving|CPU|\bmouse\b|[Gg]raphics|delay|Separate process|overlay|Transparency|refresh rate|Instant|indexing|Waiting|IPv4'
    'Desktop and files'    = '^\w+ Desktop and files\||File Explorer|desktop|[Ss]hortcut|wallpaper|extensions|[Dd]rive letters|long file|Dark mode|scroll bars|Lock screen|sign-in picture'
    'Taskbar and Start'    = '[Tt]askbar|\bStart\b(?! )|(in|pins in|Start) (Start|lists|menu)\b|Alt\+Tab|[Ss]nap|minimise|Task View|Layout bar|Phone panel'
    'Background programs'  = '^(svc|bgsvc|task|startask) |[Bb]ackground'
    'Browsers'             = '\bEdge\b|Chrome|Brave|[Bb]rowser'
    'Right-click menu'     = '^ctxmenu |[Rr]ight-click'
    'Security and privacy' = 'security\||[Ss]ecurity|[Ss]ign-in passwords|unwanted|[Nn]etwork access|Remote Assistance|Location|Find my device|camera|network shares|[Nn]earby|[Cc]lipboard|AutoPlay|syncing|Settings sync'
}
function Get-Topics($Item) {
    $t = "$($Item.Kind) $($Item.Level)|$($Item.Name)|$($Item.Note)"
    $hit = @(foreach ($k in $script:Topics.Keys) { if ($t -cmatch $script:Topics[$k]) { $k } }); "|$($(if ($hit) { $hit } else { 'Everything else' }) -join '|')|"
}
function Update-Topics {
    $box = $script:UI.Topics; $box.Children.Clear(); $script:Topic = ''; $all = @($script:Rows | ForEach-Object Topics | Where-Object { $_ })
    $box.Visibility = if ($all.Count -gt 12) { 'Visible' } else { 'Collapsed' }; if ($all.Count -le 12) { return }
    foreach ($k in @('Everything') + @($script:Topics.Keys) + 'Everything else') {
        $n = if ($k -eq 'Everything') { $all.Count } else { @($all | Where-Object { $_.Contains("|$k|") }).Count }; if (-not $n) { continue }
        $b = New-Object Windows.Controls.RadioButton -Property @{ Content = "$(Tr $k) $n"; Tag = $(if ($k -eq 'Everything') { '' } else { $k }); IsChecked = $k -eq 'Everything' }; $b.Style = $script:Form.FindResource('Chip')
        $b.Add_Checked({ $script:Topic = "$($this.Tag)"; Update-Search }); [void]$box.Children.Add($b)
    }
}
function Get-UndoText($Item) {
    switch ($Item.Kind) {
        'app' { 'You can install it again under Add back, if Microsoft still offers it. Data inside the app is lost.' }
        { $_ -in 'files', 'winclean', 'delivery', 'bin', 'cleanup', 'recent' } { 'This cannot be undone.' }
        { $_ -in 'startup', 'startask' } { 'You can turn it on again under Add back.' }
        'oldrestore' { 'This cannot be undone. The newest one stays.' }
        'storeapp' { 'You can get it from the Microsoft Store again. Data inside the app is lost.' }
        'driver' { 'A copy is saved first. Check and repair, Put saved drivers back, installs it again.' }
        'program' { if ($Item.Launcher) { 'Opens the program it came from, such as Steam. Finish there.' } else { 'To get it back you need its installer again.' } }
        'leftdir' { 'You can get it back from the Recycle Bin, unless it is too big for it.' }
        'leftover' { 'A backup file is saved first.' }
        'leftkey' { 'A backup file is saved first.' }
        { $_ -in 'shortcut', 'msi' } { 'You can get it back from the Recycle Bin.' }
        'emptydir' { 'Only folders are deleted. There are no files in them.' }
        { $_ -in 'tool' } { '' }
        'winget' { 'You can remove it again under Uninstall programs.' }
        'update' { 'To go back you need the old installer.' }
        'point' { 'A deleted point cannot come back.' }
        default { 'You can undo this under Add back.' }
    }
}
function Get-DetailLines($Item) {
    if ($Item.Kind -in 'update', 'point') { return }
    switch ($Item.Kind) {
        'files'    { foreach ($x in $Item.Top) { "$($x.FullName)  ($(Format-Size $x.Length))" }; if ($Item.Count -gt @($Item.Top).Count) { "... and $($Item.Count - @($Item.Top).Count) smaller files" } }
        'reg'      { foreach ($t in $Item.Targets) { $p, $n, $v = Split-Setting $t; "$n = $(if ("$v" -eq '') { '(empty)' } else { $v })`n$($p -replace ':', '')" } }
        'leftover' { ($Item.Targets[0] -split '\|')[1, 2] -join '  ' }
        'startup'  { ($Item.Targets[0] -split '\|', 2)[1] }
        'tool'     { }
        'program'  { "Runs: $($Item.Targets[0])"; if ($Item.Folder) { "Folder: $($Item.Folder)" } }
        'leftdir'  { $Item.Targets[0]; foreach ($x in Get-OwnFiles $Item.Targets[0] 0 2 | Sort-Object Length -Descending | Select-Object -First 50) { "$($x.FullName.Substring($Item.Targets[0].Length))  ($(Format-Size $x.Length))" } }
        'startask' { $Item.Targets[0] }
        'ctxmenu'  { $Item.Targets -replace '^(clsid|verb):', '' }
        'driver'   { $Item.Targets[0] }
        'leftkey'  { $Item.Targets[0] -replace '^key\|', '' -replace '\|$', '' }
        default    { foreach ($t in $Item.Targets) { ($t -split '\|')[0] } }
    }
}

# ---- Languages. A language is one file in the languages folder: "English text": "translated text". It holds text only, never code.
$script:LangDir = if ($PSScriptRoot) { Join-Path $PSScriptRoot 'languages' }; $script:Lang = 'en'
function Tr($Text) { if ($script:Lang -eq 'en') { "$Text" } else { [WinUlt.Words]::T("$Text") } }
function Get-Languages {
    [pscustomobject]@{ Code = 'en'; Name = 'English' }
    if ($script:LangDir -and (Test-Path -LiteralPath $script:LangDir)) { foreach ($f in [IO.Directory]::GetFiles($script:LangDir, '*.json')) { $j = Read-Language ([IO.Path]::GetFileNameWithoutExtension($f)); if ($j) { [pscustomobject]@{ Code = [IO.Path]::GetFileNameWithoutExtension($f); Name = "$($j.Name)" } } } }
}
function Read-Language($Code) {
    if ($Code -notmatch '^[a-z]{2,3}(-[A-Za-z]{2,4})?$' -or -not $script:LangDir) { return }
    $f = Join-Path $script:LangDir "$Code.json"; if (-not (Test-Path -LiteralPath $f) -or (Get-Item -LiteralPath $f).Length -gt 2MB) { return }
    try { $j = [IO.File]::ReadAllText($f) | ConvertFrom-Json; if ($j.Name -and $j.Text) { $j } } catch { }
}
function Set-Language($Code) {
    Add-Native; $j = if ($Code -ne 'en') { Read-Language $Code }; $script:SectionCache = @{}
    if (-not $j) { $script:Lang = 'en'; [WinUlt.Words]::Load(@(), @()); return }
    $p = @($j.Text.PSObject.Properties | Where-Object { "$($_.Value)" }); [WinUlt.Words]::Load([string[]]@($p | ForEach-Object Name), [string[]]@($p | ForEach-Object { "$($_.Value)" })); $script:Lang = $Code
}
# The language somebody chose, or the one Windows is in.
function Get-WantedLanguage {
    $f = Join-Path $script:DataDir 'language.txt'; $c = if (Test-Path -LiteralPath $f) { "$(Get-Content -LiteralPath $f -TotalCount 1)".Trim() }
    if ($c) { $c } else { [Globalization.CultureInfo]::CurrentUICulture.TwoLetterISOLanguageName }
}
# Text that is fixed in the window keeps its English original, so the language can change while it is open.
function Initialize-WindowText($Window) {
    $script:FixedText = New-Object System.Collections.ArrayList; $todo = New-Object System.Collections.Queue; $todo.Enqueue($Window)
    while ($todo.Count) {
        $e = $todo.Dequeue()
        $p = if ($e -is [Windows.Controls.TextBlock]) { 'Text' } elseif ($e -is [Windows.Controls.ContentControl] -and $e.Content -is [string]) { 'Content' }
        if ($p -and "$($e.$p)" -cmatch '[A-Za-z]{2}') { [void]$script:FixedText.Add(@($e, $p, $e.$p)) }
        if ($e -is [Windows.UIElement]) { $a = [Windows.Automation.AutomationProperties]::GetName($e); if ($a) { [void]$script:FixedText.Add(@($e, 'Read', $a)) } }
        foreach ($k in [Windows.LogicalTreeHelper]::GetChildren($e)) { if ($k -is [Windows.DependencyObject]) { $todo.Enqueue($k) } }
    }
    # Everything written later goes through the same lookup.
    foreach ($e in $script:UI.Values) {
        $d = if ($e -is [Windows.Controls.TextBlock]) { [Windows.Controls.TextBlock]::TextProperty, [Windows.Controls.TextBlock] } elseif ($e -is [Windows.Controls.Button]) { [Windows.Controls.ContentControl]::ContentProperty, [Windows.Controls.Button] } else { continue }
        $n = $d[0].Name; $h = if ($n -eq 'Text') { { param($s) if ($script:Lang -ne 'en') { $t = Tr $s.Text; if ($t -cne $s.Text) { $s.Text = $t } } } } else { { param($s) if ($script:Lang -ne 'en' -and $s.Content -is [string]) { $t = Tr $s.Content; if ($t -cne $s.Content) { $s.Content = $t } } } }
        [ComponentModel.DependencyPropertyDescriptor]::FromProperty($d[0], $d[1]).AddValueChanged($e, [EventHandler]$h)
    }
}
function Update-WindowText { foreach ($x in $script:FixedText) { $t = Tr $x[2]; if ($x[1] -eq 'Read') { [Windows.Automation.AutomationProperties]::SetName($x[0], $t) } else { $x[0].($x[1]) = $t } } }
function Select-Language {
    $l = @(Get-Languages); if (-not (Show-Ask 'Choose a language' '' 'Use this' 'Cancel' '' @($l | ForEach-Object Name)) -or $script:Picked -lt 0) { return }
    $c = $l[$script:Picked].Code; New-DataDir; [IO.File]::WriteAllText((Join-Path $script:DataDir 'language.txt'), $c); Set-Language $c
    # Text written later is emptied first, so that writing the same words again counts as a change.
    $fixed = @($script:FixedText | ForEach-Object { $_[0] }); foreach ($e in $script:UI.Values) { if ($e -is [Windows.Controls.TextBlock] -and $e.Text -and $fixed -notcontains $e) { $e.Text = '' } }
    Update-WindowText; Update-Home; Show-Page 'Settings'
}
function New-StripWindow {
    Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms
    Add-Native
    $w = [Windows.Markup.XamlReader]::Parse($script:Xaml)
    $script:UI = @{}
    [regex]::Matches($script:Xaml, 'x:Name="(\w+)"') | ForEach-Object { $n = $_.Groups[1].Value; $e = $w.FindName($n); if ($e) { $script:UI[$n] = $e } }
    Set-Language (Get-WantedLanguage); Initialize-WindowText $w; Update-WindowText
    if (-not $script:Theme) { $script:Theme = if ((Get-RegValue 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' 'AppsUseLightTheme') -eq 0) { 'dark' } else { 'light' } }
    foreach ($c in $script:Look[$script:Theme].GetEnumerator()) { $w.Resources[$c.Key] = [Windows.Media.SolidColorBrush][Windows.Media.ColorConverter]::ConvertFromString($c.Value) }
    # High contrast users get their own colours.
    if ([Windows.SystemParameters]::HighContrast) {
        $sc = [Windows.SystemColors]
        foreach ($c in @{ Bg = $sc::WindowColor; Side = $sc::WindowColor; Card = $sc::WindowColor; Hover = $sc::ControlColor; Line = $sc::WindowTextColor; Text = $sc::WindowTextColor; Muted = $sc::WindowTextColor; Accent = $sc::HighlightColor; AccentHover = $sc::HighlightColor; OnAccent = $sc::HighlightTextColor; Warn = $sc::WindowTextColor }.GetEnumerator()) { $w.Resources[$c.Key] = New-Object Windows.Media.SolidColorBrush $c.Value }
    }
    $area = [Windows.SystemParameters]::WorkArea
    $w.Width = [Math]::Min($w.Width, $area.Width - 20); $w.Height = [Math]::Min($w.Height, $area.Height - 20)
    $w.MinWidth = [Math]::Min($w.MinWidth, $w.Width); $w.MinHeight = [Math]::Min($w.MinHeight, $w.Height)
    $w.Add_SourceInitialized({
        $h = (New-Object Windows.Interop.WindowInteropHelper $script:Form).Handle
        $on = [int]($script:Theme -eq 'dark'); [void][WinUlt.Native]::DwmSetWindowAttribute($h, 20, [ref]$on, 4)
        $c = $script:Look[$script:Theme].Side; $v = [Convert]::ToInt32($c.Substring(5, 2) + $c.Substring(3, 2) + $c.Substring(1, 2), 16); [void][WinUlt.Native]::DwmSetWindowAttribute($h, 35, [ref]$v, 4)
    })
    $w
}
# A question or message inside the window. Returns $true for the main button. Without $No there is only one button.
function Show-Ask($Title, $Text, $Yes, $No, $Note, $Options) {
    $u = $script:UI; $u.AskOptions.Children.Clear()
    foreach ($o in $Options) {
        $b = New-Object Windows.Controls.RadioButton -Property @{ Content = (Tr $o); GroupName = 'Ask'; Margin = '0,6,0,0'; VerticalContentAlignment = 'Center'; IsChecked = $u.AskOptions.Children.Count -eq 0 }
        $b.SetResourceReference([Windows.Controls.Control]::ForegroundProperty, 'Text'); [void]$u.AskOptions.Children.Add($b)
    }
    $u.AskTitle.Text = $Title; $u.AskText.Text = $Text; $u.AskNote.Text = "$Note"; $u.AskNote.Visibility = if ($Note) { 'Visible' } else { 'Collapsed' }
    $u.AskYes.Content = $Yes; $u.AskNo.Content = "$No"; $u.AskNo.Visibility = if ($No) { 'Visible' } else { 'Collapsed' }
    $script:Answer = $false; $script:AskFrame = New-Object Windows.Threading.DispatcherFrame
    $u.Body.IsEnabled = $false; $u.Dialog.Visibility = 'Visible'; $script:Form.UpdateLayout()
    [void]$(if ($No) { $u.AskNo.Focus() } else { $u.AskYes.Focus() })
    [Windows.Threading.Dispatcher]::PushFrame($script:AskFrame)
    $script:Picked = -1; for ($n = 0; $n -lt $u.AskOptions.Children.Count; $n++) { if ($u.AskOptions.Children[$n].IsChecked) { $script:Picked = $n } }
    $u.Dialog.Visibility = 'Collapsed'; $u.Body.IsEnabled = $true; $script:AskFrame = $null
    $script:Answer
}
function Set-Busy([bool]$On, $Text) {
    $script:Busy = $On; $u = $script:UI
    foreach ($n in 'NavHome', 'NavClean', 'NavStrip', 'NavBack', 'NavInstall', 'NavPrograms', 'NavSpace', 'NavTools', 'NavSettings', 'ListPage', 'HomePage', 'SettingsPage', 'Bar') { $u[$n].IsEnabled = -not $On }
    $u.Progress.Visibility = if ($On) { 'Visible' } else { 'Hidden' }; $u.Progress.Value = 0; $u.Stop.Visibility = 'Collapsed'; $script:StopNow = $false
    if ($Text) { $u.Intro.Text = $Text }
    Step-Window -Now
}
function Get-Section($Key) {
    if (-not $script:SectionCache) { $script:SectionCache = @{} }
    if (-not $script:SectionCache[$Key]) { $t, $x = $script:Sections[$Key] -split '\|'; $script:SectionCache[$Key] = New-Object WinUlt.Section -Property @{ Title = (Tr $t); Text = (Tr $x); Key = $Key } }
    $script:SectionCache[$Key]
}
function New-Row($Item, $Name, $Note, $Section, $Right, [long]$Size, $Warn, $Icon) {
    $r = New-Object WinUlt.Row -Property @{ Name = (Tr $Name); Note = (Tr $Note); Section = (Get-Section $Section); Right = (Tr $Right); Size = $Size; Warn = [bool]$Warn; IsTool = [bool]$Icon; Icon = "$Icon" }
    $r.Item = $Item; $r.add_PropertyChanged({ if (-not $script:Many) { Update-Count } })
    $r
}
function Get-PageRows($Page) {
    switch ($Page) {
        'Clean' { foreach ($i in $script:CleanItems | Where-Object Level -ne 'Checks and repair' | Sort-Object { -$_.Size }) { New-Row $i $i.Name $i.Note $i.Level $(if ($i.Size) { Format-Size $i.Size }) $i.Size } }
        'Programs' {
            foreach ($i in $script:LeftBehind) { New-Row $i $i.Name $i.Note $i.Level $(if ($i.Size) { Format-Size $i.Size }) $i.Size }
            foreach ($i in @(Get-StoreApps) + @(Get-UnusedDrivers)) { New-Row $i $i.Name $i.Note $i.Level }
            foreach ($i in Get-Programs | Sort-Object Name) { New-Row $i $i.Name $i.Note $i.Level $(if ($i.Size) { Format-Size $i.Size }) $i.Size ($i.Level -eq 'Needed by others') }
        }
        'Install' { $have = Get-InstalledPrograms; foreach ($i in $script:AppList) { New-Row $i $i.Name $i.Note $i.Level $(if (Test-InstalledApp $i $have) { 'Installed' }) } }
        'Space' { Get-SpaceRows }
        'Updates' { foreach ($i in $script:UpdateRows) { New-Row $i $i.Name $i.Note $i.Level } }
        'Access' { foreach ($i in Get-AccessItems) { $r = New-Row $i $i.Name $i.Note $i.Level $(if ($i.Kind -eq 'access') { if ($i.On) { 'Allowed' } else { 'Blocked' } }) 0 (-not $i.On) ([char]$(if ($i.Kind -ne 'access') { 0xE946 } elseif ($i.On) { 0xE73E } else { 0xE711 })); $r } }
        'Points' { try { foreach ($i in Get-PointItems) { New-Row $i $i.Name $i.Note $i.Level $(if ($i.Newest) { 'Newest' }) } } catch { } }
        'Find' { $script:FindRows }
        'Tools' { foreach ($i in $script:CleanItems | Where-Object Kind -eq 'tool') { New-Row $i $i.Name $i.Note $(switch ($i.Targets[0]) { { $_ -in 'internet', 'update', 'repair', 'icons', 'store', 'dns', 'removeupdate', 'driversback' } { 'Fix' } { $_ -in 'report', 'smooth', 'startup', 'duplicates', 'extensions', 'scan', 'disk', 'drives' } { 'Look' } { $_ -like 'wim*' } { 'Image' } default { 'Care' } }) '' 0 $false ([char][int]$script:ToolIcons[$i.Targets[0]]) } }
        'Strip' { foreach ($i in $script:Catalog) { if (@(Get-Pending $i).Count) { $weak = $i.Level -eq 'Weakens security'; $r = New-Row $i (Get-Label $i) $i.Note $i.Level $(if ($weak) { 'Less secure' }) 0 $weak; $r.Topics = Get-Topics $i; $r } } }
        'Back'  {
            foreach ($i in Get-BackItems) {
                $parts = @(Get-Missing $i); if (-not $parts.Count) { continue }
                $own = $i.Kind -in 'startup', 'startask' -or $script:BackCatalog.Contains($i)
                $note = if ($own) { $i.Note } elseif ($i.Level -eq 'Weakens security') { 'Turns this protection back on' } elseif ($i.Kind -eq 'ctxmenu') { 'Shows it in the right-click menu again' } elseif ($i.Level -in 'Speed and feel', 'Desktop and files', 'Stronger security') { 'Goes back to how Windows normally does it' } else { 'Turns it back on' }
                $from = if ($i.Kind -in 'addapp', 'addprogram', 'store') { 'Microsoft' } elseif ($i.Kind -in 'startup', 'startask') { '' } elseif ($parts | Where-Object { $script:Saved.ContainsKey($_) }) { 'Your old setting' } else { 'Windows default' }
                $r = New-Row $i $(if ($i.Kind -eq 'ctxmenu') { $i.Name -replace '^Hide ', 'Right-click menu: ' } else { $i.Name }) $note $(if ($own) { $i.Level } else { 'Settings and services' }) $from 0; $r.Topics = Get-Topics $i; $r
            }
        }
    }
}
# The current folder of the space page, or every drive when nothing was measured yet.
function Get-SpaceRows {
    $n = $script:SpaceAt
    $title = if ($n) { "$($n.Path)|$(Format-Size $n.Size) in $('{0:N0}' -f $n.Files) files" } else { 'Drives|Click a drive to measure it. Nothing is changed or deleted.' }
    $t, $x = $title -split '\|'; $null = Get-Section 'Space'; $script:SectionCache['Space'] = New-Object WinUlt.Section -Property @{ Title = $t; Text = $x; Key = 'Space' }
    if (-not $n) {
        foreach ($d in [IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -in 'Fixed', 'Removable' -and $_.IsReady }) {
            $used = $d.TotalSize - $d.TotalFreeSpace
            $r = New-Row ([pscustomobject]@{ Drive = $d.Name }) "Drive $($d.Name.TrimEnd('\')) $($d.VolumeLabel)" "$(Format-Size $d.TotalFreeSpace) free of $(Format-Size $d.TotalSize)" 'Space' "$(Format-Size $used) used" 0 $false ([char]0xEDA2)
            $r.HasShare = $true; $r.Share = 100 * $used / [Math]::Max([long]1, $d.TotalSize); $r
        }
        return
    }
    $rest = $n.Size; $shown = 0
    foreach ($k in $n.Kids) {
        if ($shown -ge 200 -or $k.Size -le 0) { break }
        $rest -= $k.Size; $shown++
        $r = New-Row ([pscustomobject]@{ Node = $k }) $k.Name $(if ($k.IsFile) { 'File' } else { "$('{0:N0}' -f $k.Files) files" }) 'Space' (Format-Size $k.Size) 0 $false ([char]$(if ($k.IsFile) { 0xE8A5 } else { 0xE8B7 }))
        $r.HasShare = $true; $r.Share = 100 * $k.Size / [Math]::Max([long]1, $n.Size); $r
    }
    if ($rest -gt 0) { New-Row ([pscustomobject]@{ Node = $null }) 'Everything smaller' 'Files and folders too small to list' 'Space' (Format-Size $rest) 0 $false ([char]0xE712) }
}
# Through Explorer, so nothing opened from here gets admin rights.
function Open-InExplorer($Path, [switch]$Select) {
    if ($Select) { Start-Process explorer.exe "/select,`"$Path`"" } elseif ($Path.Length -le 3) { Start-Process explorer.exe $Path } else { Start-Process explorer.exe "`"$Path`"" }
}
function Open-Space($Item) {
    if ($script:Busy) { return }
    if ($Item.Drive) {
        Set-Busy $true "Measuring $($Item.Drive)..."; $u = $script:UI; $u.Stop.Content = 'Stop'; $u.Stop.Visibility = 'Visible'
        try {
            $used = try { $d = New-Object IO.DriveInfo $Item.Drive; [Math]::Max([long]1, $d.TotalSize - $d.TotalFreeSpace) } catch { 1 }
            $job = [WinUlt.SpaceScan]::Start($Item.Drive); $script:SpaceJob = $job
            while (-not $job.Done) { $job.Stop = [bool]$script:StopNow; $u.Intro.Text = "Measuring $($Item.Drive) $('{0:N0}' -f $job.Files) files, $(Format-Size $job.Bytes)"; $u.Progress.Value = [Math]::Min(99, 100 * $job.Bytes / $used); Step-Window -Now; Start-Sleep -Milliseconds 60 }
            $script:SpaceNote = if ($job.Stop) { 'You stopped early, so sizes are too low.' } elseif ($job.Refused) { "Windows kept $('{0:N0}' -f $job.Refused) folders closed, so their size is missing." } else { '' }
            if ($job.Error) { throw $job.Error }
            $script:SpaceAt = $job.Root
        } catch { [void](Show-Ask 'The drive could not be measured' $_.Exception.Message 'OK') }
        finally { Set-Busy $false; Show-Page 'Space' }
    } elseif ($Item.Node -and $Item.Node.IsFile) { Open-InExplorer $Item.Node.Path -Select }
    elseif ($Item.Node) { $script:SpaceAt = $Item.Node; Show-Page 'Space' }
}
function Update-Count {
    if ($script:Page -eq 'Space') { $script:UI.Count.Text = if ($script:SpaceAt) { $script:SpaceAt.Path } else { '' }; $script:UI.Run.IsEnabled = [bool]$script:SpaceAt; return }
    $on = @($script:Rows | Where-Object On); $size = ($on | Measure-Object Size -Sum).Sum
    $script:UI.Count.Text = if ($on.Count) { "$($on.Count) selected$(if ($size) { ', ' + (Format-Size $size) })" } else { 'Nothing selected' }
    $script:UI.Run.IsEnabled = $on.Count -gt 0; $script:UI.Clear.IsEnabled = $on.Count -gt 0
}
function Set-Ticks([scriptblock]$Which) { $script:Many = $true; foreach ($r in $script:Rows) { $r.On = [bool](& $Which $r) }; $script:Many = $false; Update-Count }
function Show-Detail($Row) {
    $u = $script:UI; $script:Current = $Row
    if (-not $Row -or $Row.IsTool) { $u.Detail.Visibility = 'Collapsed'; return }
    $i = $Row.Item; $u.DetailName.Text = $Row.Name; $u.DetailText.Text = $Row.Note
    $back = $script:Page -eq 'Back'
    $u.DetailUndo.Text = if ($back) { '' } else { Get-UndoText $i }; $u.DetailUndo.Visibility = if ($u.DetailUndo.Text) { 'Visible' } else { 'Collapsed' }
    $lines = @(Get-DetailLines $i); $u.DetailList.ItemsSource = [string[]]@($lines | ForEach-Object { Tr $_ })
    $u.DetailHead.Text = if (-not $lines.Count) { '' } elseif ($i.Kind -eq 'files') { "$($i.Count) files, biggest first" } else { 'Exactly what this touches' }
    $u.DetailRun.Content = switch ($script:Page) { 'Back' { 'Add back only this' } 'Clean' { 'Do only this' } 'Programs' { if ($i.Kind -eq 'program') { 'Uninstall only this' } else { 'Remove only this' } } 'Install' { 'Install only this' } 'Updates' { 'Update only this' } 'Points' { 'Delete only this' } default { 'Apply only this' } }
    $u.Detail.Visibility = 'Visible'
}
$script:PageText = @{
    Home     = @('Home', '')
    Clean    = @('Clean up', 'Select what to clean. Click a line to see exactly which files it covers.', 'Clean selected')
    Strip    = @('Remove and tweak', 'Select what you want gone or changed. Click a line to see exactly what it touches.', 'Apply selected')
    Back     = @('Add back', 'Everything here is off or missing on this PC. Select what you want again.', 'Add back selected')
    Install  = @('Install programs', 'Select what you want and install it all in one go. No ads, no extra toolbars.', 'Install selected')
    Programs = @('Uninstall programs', 'Select what you want gone. This app then looks for what was left behind.', 'Uninstall selected')
    Space    = @('Disk space', 'Click a folder to look inside, or a file to find it in File Explorer.', 'Open in File Explorer')
    Tools    = @('Check and repair', 'Click a tool to run it. You are asked before anything changes.')
    Updates  = @('Update programs', 'These programs have a new version. Select what you want to update.', 'Update selected')
    Access   = @('App permissions', 'Which apps can use your camera, microphone and location. An app that is open may need to be started again.')
    Points   = @('Restore points', 'Select points to delete them, or make a new one.', 'Delete selected')
    Find     = @('Search everything', 'Click a result to go to it.')
    Settings = @('Settings', '')
}
function Show-Page($Page) {
    $u = $script:UI; $script:Page = $Page; $text = $script:PageText[$Page]
    $u.Title.Text = $text[0]; $u.Intro.Text = $text[1]; $u.Intro.Visibility = if ($text[1]) { 'Visible' } else { 'Collapsed' }; $u.Big.Text = ''
    $sub = $Page -in 'Updates', 'Access', 'Points', 'Find'; $isList = $sub -or $Page -in 'Clean', 'Strip', 'Back', 'Install', 'Programs', 'Space', 'Tools'
    $u.ListPage.Visibility = if ($isList) { 'Visible' } else { 'Collapsed' }; $u.HomePage.Visibility = if ($Page -eq 'Home') { 'Visible' } else { 'Collapsed' }
    $u.SettingsPage.Visibility = if ($Page -eq 'Settings') { 'Visible' } else { 'Collapsed' }; $u.Bar.Visibility = if ($isList -and $Page -ne 'Tools') { 'Visible' } else { 'Collapsed' }
    Show-Detail $null
    if ($Page -eq 'Home') { Update-Home; return }
    if ($Page -eq 'Settings') { Update-Settings; return }
    $u.Search.Text = ''; $u.Run.Content = "$($text[2])"
    $u.Pick.Visibility = if ($Page -in 'Clean', 'Strip') { 'Visible' } else { 'Collapsed' }; $u.UndoAll.Visibility = if ($Page -eq 'Back') { 'Visible' } else { 'Collapsed' }
    $x = @{ Strip = 'Ready-made setups'; Updates = 'Check again'; Points = 'Make a restore point' }[$Page]; $u.Extra.Content = "$x"; $u.Extra.Visibility = if ($x) { 'Visible' } else { 'Collapsed' }
    $u.Run.Visibility = if ($text[2]) { 'Visible' } else { 'Collapsed' }; $u.Count.Visibility = $u.Run.Visibility
    $space = $Page -eq 'Space'; $u.Clear.Visibility = if ($space -or -not $text[2]) { 'Collapsed' } else { 'Visible' }; $u.SpaceUp.Content = if ($sub) { 'Back' } else { 'Up one level' }; $u.SpaceUp.Visibility = if ($sub -or ($space -and $script:SpaceAt)) { 'Visible' } else { 'Collapsed' }
    foreach ($b in 'ListOpen', 'ListSave') { $u[$b].Visibility = if ($Page -eq 'Install') { 'Visible' } else { 'Collapsed' } }
    if ($space) { if (-not $script:SpaceAt) { $u.Bar.Visibility = 'Collapsed' } elseif ($script:SpaceNote) { $u.Intro.Text = "$($text[1]) $($script:SpaceNote)" } }
    $order = @($script:Sections.Keys)
    $script:Rows = @(Get-PageRows $Page)
    $all = $script:Rows; $list = New-Object 'System.Collections.ObjectModel.ObservableCollection[WinUlt.Row]'
    foreach ($k in $order) { foreach ($r in $all) { if ($r.Section.Key -eq $k) { $list.Add($r) } } }
    $script:Rows = @($list)
    $view = [Windows.Data.CollectionViewSource]::GetDefaultView($list)
    $view.GroupDescriptions.Add((New-Object Windows.Data.PropertyGroupDescription 'Section'))
    $script:View = $view; $u.List.ItemsSource = $view; $u.List.SelectedIndex = -1
    $e = $u.List; while ($e -isnot [Windows.Controls.ScrollViewer] -and [Windows.Media.VisualTreeHelper]::GetChildrenCount($e)) { $e = [Windows.Media.VisualTreeHelper]::GetChild($e, 0) }; if ($e -is [Windows.Controls.ScrollViewer]) { $e.ScrollToTop() }
    if ($Page -eq 'Clean') { $u.Big.Text = Format-Size (($script:Rows | Where-Object { $_.Section.Key -ne 'Privacy' } | Measure-Object Size -Sum).Sum) }
    elseif ($space) { if ($script:SpaceAt) { $u.Big.Text = Format-Size $script:SpaceAt.Size } }
    elseif ($Page -eq 'Install') { $u.Big.Text = "$(@($script:Rows | Where-Object Right).Count) installed" }
    elseif ($Page -notin 'Tools', 'Access', 'Find') { $u.Big.Text = "$(@($script:Rows | Where-Object { $_.Section.Key -ne 'Left behind' }).Count)" }
    Update-Topics; Update-Search; Update-Count
}
function Update-Search {
    $u = $script:UI; $script:Find = $u.Search.Text.Trim(); $u.SearchHint.Visibility = if ($u.Search.Text) { 'Hidden' } else { 'Visible' }
    $script:View.Filter = if ($script:Find -or $script:Topic) { [Predicate[object]] { param($r) (-not $script:Topic -or "$($r.Topics)".Contains("|$($script:Topic)|")) -and (-not $script:Find -or "$($r.Name) $($r.Note)".IndexOf($script:Find, [StringComparison]::OrdinalIgnoreCase) -ge 0) } } else { $null }
    $u.Empty.Text = if ($script:Find) { "Nothing here matches `"$($script:Find)`"." } else { $(if ($script:Page -eq 'Updates') { 'All programs winget knows are up to date.' } elseif ($script:Page -eq 'Points') { 'There are no restore points.' } elseif ($script:Page -in 'Programs', 'Space', 'Install', 'Access', 'Find') { 'Nothing here.' } else { 'Nothing to do here. This PC is already set up this way.' }) }
    $u.Empty.Visibility = if ($u.List.Items.Count) { 'Collapsed' } else { 'Visible' }
}
function New-Line($Left, $Right) {
    $d = New-Object Windows.Controls.DockPanel -Property @{ Margin = '0,3' }
    $b = New-Object Windows.Controls.TextBlock -Property @{ Text = (Tr $Right); Margin = '16,0,0,0' }; [Windows.Controls.DockPanel]::SetDock($b, 'Right'); [void]$d.Children.Add($b)
    $a = New-Object Windows.Controls.TextBlock -Property @{ Text = (Tr $Left); TextWrapping = 'Wrap' }; $a.SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, 'Muted'); [void]$d.Children.Add($a)
    $d
}
function Update-Home {
    $u = $script:UI
    $size = ($script:CleanItems | Where-Object { $_.Level -notin 'Privacy', 'Checks and repair' } | Measure-Object Size -Sum).Sum
    $quick = ($script:CleanItems | Where-Object Level -eq 'Everyday cleaning' | Measure-Object Size -Sum).Sum
    $u.HomeClean.Text = "$(Format-Size $size) can be cleaned"
    $u.HomeCleanText.Text = if ($quick) { "Quick clean removes $(Format-Size $quick) of old temporary files, logs and crash reports." } else { 'No old temporary files, logs or crash reports right now.' }
    $u.GoQuick.IsEnabled = $quick -gt 0
    $n = @($script:Catalog | Where-Object { $_.Level -eq 'Recommended' -and @(Get-Pending $_).Count }).Count
    $u.HomeStrip.Text = if ($n) { "$n $(if ($n -eq 1) { 'thing is' } else { 'things are' }) safe to remove" } else { 'All safe removals are done' }
    $c = @(Get-CameBack).Count; $u.CameBack.Visibility = if ($c) { 'Visible' } else { 'Collapsed' }; Update-Compare; $u.CameBackText.Text = "$c of your choices $(if ($c -eq 1) { 'is' } else { 'are' }) no longer in place"
    $u.HomeStats.Children.Clear()
    $os = try { Get-CimInstance Win32_OperatingSystem -Property Caption, BuildNumber, TotalVisibleMemorySize, FreePhysicalMemory } catch { }
    foreach ($d in [IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -eq 'Fixed' -and $_.IsReady }) { [void]$u.HomeStats.Children.Add((New-Line "Drive $($d.Name.TrimEnd('\')) $($d.VolumeLabel)" "$(Format-Size $d.AvailableFreeSpace) free of $(Format-Size $d.TotalSize)")) }
    if ($os) { [void]$u.HomeStats.Children.Add((New-Line 'Memory in use' ('{0:N1} of {1:N1} GB' -f (($os.TotalVisibleMemorySize - $os.FreePhysicalMemory) / 1MB), ($os.TotalVisibleMemorySize / 1MB)))) }
    [void]$u.HomeStats.Children.Add((New-Line 'Running processes' @(Get-Process).Count))
    [void]$u.HomeStats.Children.Add((New-Line 'WinUltimate version' $script:Version)); if ($os) { [void]$u.HomeStats.Children.Add((New-Line 'Windows' "$($os.Caption -replace 'Microsoft ', '') (build $($os.BuildNumber))")) }
    $h = @(Get-History); if ($h.Count) { [void]$u.HomeStats.Children.Add((New-Line 'Cleaned so far with this app' (Format-Size ($h | Measure-Object Freed -Sum).Sum))) }
    if ($script:ScanNotes) { [void]$u.HomeStats.Children.Add((New-Line 'Parts Windows would not let this app check' @($script:ScanNotes | Select-Object -Unique).Count)) }
}
function Update-Settings {
    $u = $script:UI; $script:Daily = $null -ne (Get-TaskEnabled "\$($script:CleanTask)")
    $u.SetDaily.Content = if ($script:Daily) { 'Turn off' } else { 'Turn on' }
    $u.SetDailyText.Text = if ($script:Daily) { 'On. Runs the everyday cleaning once a day while the PC is idle.' } else { 'Off. Runs the everyday cleaning once a day, only while the PC is idle.' }
    $u.LanguageText.Text = "$((Get-Languages | Where-Object Code -eq $script:Lang).Name)"
    $u.GetNewText.Text = "You have version $($script:Version). Looks at this app's page on GitHub, only when you click."
    $n = @($script:Choices).Count; $u.ChoiceSave.IsEnabled = $n -gt 0
    $u.ChoiceText.Text = if ($n) { "$(Format-Count $n 'thing') you removed or changed. Save this list to do the same on another PC or after installing Windows again." } else { 'Nothing yet. What you apply under Remove and tweak is remembered here. You can also open a file from another PC.' }
    $u.KeepList.Children.Clear()
    foreach ($k in $script:Keep) {
        $b = New-Object Windows.Controls.Button -Property @{ Content = (Tr 'Remove'); Tag = $k }; $b.Style = $script:Form.FindResource('Link'); $b.Add_Click({ Save-KeepList @($script:Keep | Where-Object { $_ -ne $this.Tag }); $script:CleanStale = $true; Update-Settings })
        $d = New-Object Windows.Controls.DockPanel; [Windows.Controls.DockPanel]::SetDock($b, 'Right'); [void]$d.Children.Add($b)
        [void]$d.Children.Add((New-Object Windows.Controls.TextBlock -Property @{ Text = $k; TextWrapping = 'Wrap'; VerticalAlignment = 'Center' })); [void]$u.KeepList.Children.Add($d)
    }
    $f = Join-Path $script:DataDir 'Winapp2.ini'; $has = Test-Path -LiteralPath $f
    $u.GetRules.Content = if ($has) { 'Update' } else { 'Download' }
    $u.GetRulesText.Text = if ($has) { "Downloaded $((Get-Item -LiteralPath $f).LastWriteTime.ToString('d')). Rules for programs you have are under Clean up, More apps." } else { 'Adds cleaning rules for thousands of programs from the open Winapp2 project on GitHub. Nothing from it is ever selected for you.' }
    $u.HistoryList.Children.Clear()
    $h = @(Get-History); [array]::Reverse($h)
    if ($h.Count) { foreach ($x in $h | Select-Object -First 15) { [void]$u.HistoryList.Children.Add((New-Line "$($x.When)  $(Tr $x.What)" $(if ($x.Freed) { Format-Size $x.Freed } else { Format-Count $x.Count 'change' }))) } } else { [void]$u.HistoryList.Children.Add((New-Line 'Nothing yet.' '')) }
}
function Update-Everything($Page, $Part) {
    Set-Busy $true 'Checking this PC...'; $script:UI.Intro.Visibility = 'Visible'; $script:UI.Progress.Value = 15; Step-Window -Now
    try {
        if ($Part -ne 'clean') { Start-Questions }
        if ($Part -ne 'tweaks') { Update-CleanScan; $script:CleanStale = $false } else { $script:CleanStale = $true }; $script:UI.Progress.Value = 60; Step-Window -Now
        if ($Part -ne 'clean') { Update-Scan; Sync-Choices }
        try { $script:Facts = Get-Facts; if (-not (Get-Before)) { Save-Before $script:Facts } } catch { }
        $script:UI.Progress.Value = 100; Step-Window }
    catch { [void](Show-Ask 'The check did not finish' $_.Exception.Message 'OK') }
    finally { Set-Busy $false; Show-Page $Page; [GC]::Collect() }
}
function Invoke-Programs($Items) {
    $items = @($Items); if (-not $items.Count -or $script:Busy) { return }
    $apps = @($items | Where-Object Kind -eq 'program'); $left = @($items | Where-Object Kind -ne 'program')
    $many = if ($items.Count -eq 1) { 'this' } else { "these $($items.Count) things" }
    $note = if ($apps.Count) { 'Windows makes a restore point first. Close these programs before you continue.' } else { @(if ($left | Where-Object Kind -in 'leftdir', 'leftkey') { 'Folders go to the Recycle Bin. One that is too big for it is deleted for good.' }; if ($left | Where-Object Kind -eq 'storeapp') { 'Data inside these apps is lost.' }; if ($left | Where-Object Kind -eq 'driver') { 'A copy of each driver is saved first.' }) -join ' ' }
    if (-not (Show-Ask "$(if ($apps.Count) { 'Uninstall' } else { 'Remove' }) $many`?" (@($items | ForEach-Object Name) -join "`n") $(if ($apps.Count) { 'Uninstall now' } else { 'Remove now' }) 'Cancel' $note)) { return }
    $help = @($apps | Where-Object Level -eq 'Needed by others')
    if ($help.Count -and -not (Show-Ask 'Other programs may stop working' (@($help | ForEach-Object Name) -join "`n") 'Uninstall anyway' 'Cancel' 'Games, programs or your hardware may need these.')) { return }
    $u = $script:UI; $ok = 0; $bad = @(); $done = @(); $gone = @(); $step = 0
    Set-Busy $true 'Starting...'
    try {
        if ($apps | Where-Object { -not $_.Launcher }) {
            $u.Intro.Text = 'Making a restore point...'; Step-Window -Now
            if (-not (New-RestorePoint) -and -not (Show-Ask 'No restore point could be made' 'System Protection is probably turned off in Windows.' 'Continue anyway' 'Cancel' 'Uninstalled programs cannot be undone without it.')) { return }
        }
        foreach ($a in $apps) {
            $u.Intro.Text = "Uninstalling $($a.Name). Follow its own window if one opens."; $u.Progress.Value = 100 * $step++ / $items.Count
            $script:StopNow = $false; $u.Stop.Content = 'Stop waiting for this one'; $u.Stop.Visibility = 'Visible'; Step-Window -Now
            try {
                switch (Invoke-Uninstall $a) {
                    'gone'     { $ok++; $gone += $a }
                    'launcher' { $done += "$($a.Name): finish in the window that opened." }
                    default    { $bad += "$($a.Name): still installed. It was cancelled, or it is still working." }
                }
            } catch { $bad += "$($a.Name): $($_.Exception.Message)" }
        }
        $u.Stop.Visibility = 'Collapsed'
        foreach ($l in $left) {
            $u.Intro.Text = "Removing $($l.Name)"; $u.Progress.Value = 100 * $step++ / $items.Count; Step-Window -Now
            try { Remove-LeftBehind $l; $ok++; $script:LeftBehind = @($script:LeftBehind | Where-Object Id -ne $l.Id) } catch { $bad += "$($l.Name): $($_.Exception.Message)" }
        }
        if ($gone) {
            $u.Intro.Text = 'Looking for what was left behind...'; Step-Window -Now
            $rest = @(Get-Programs); $found = @(foreach ($g in $gone) { Get-LeftBehind $g $rest })
            if ($found) { $script:LeftBehind = @(@($script:LeftBehind) + $found | Where-Object { $_ } | Sort-Object Id -Unique); $done += "Left behind: $(Format-Count $found.Count 'thing'). See the top of the list. Nothing there is selected." }
        }
        if ($ok) { Add-History $(if ($apps) { "Uninstalled: $($gone.Count) programs" } else { "Removed: $(Format-Count $ok 'thing')" }) $ok 0 }
        if ($bad) { $done += @('', 'Needs a look:') + $bad }
        [void](Show-Ask $(if ($gone) { "$($gone.Count) uninstalled" } elseif ($ok) { "$ok removed" } elseif ($bad) { 'Did not finish' } else { 'Almost done' }) (($done -join "`n").Trim()) 'OK')
    } catch { [void](Show-Ask 'It stopped early' $_.Exception.Message 'OK') }
    finally { $script:CleanStale = $true; Set-Busy $false; Show-Page 'Programs' }
}
function Start-Selected($Items) { if ($script:Page -eq 'Programs') { Invoke-Programs $Items } elseif ($script:Page -in 'Install', 'Updates') { Invoke-Install $Items } elseif ($script:Page -eq 'Points') { Invoke-Points $Items } else { Invoke-Selected $Items } }
# Opens Remove and tweak with these options ticked. The user still has to apply them.
function Show-Choices($Ids) { $script:UI.NavStrip.IsChecked = $true; Set-Ticks { param($r) $r.Item.Id -in $Ids } }
function Select-File([switch]$Save, $What = 'choices') {
    $d = if ($Save) { New-Object Microsoft.Win32.SaveFileDialog -Property @{ FileName = "WinUltimate $What.json" } } else { New-Object Microsoft.Win32.OpenFileDialog }
    $d.Filter = "WinUltimate $What (*.json)|*.json"; $d.InitialDirectory = [Environment]::GetFolderPath('MyDocuments')
    if ($d.ShowDialog($script:Form)) { $d.FileName }
}
function Open-ChoiceFile {
    $f = Select-File; if (-not $f) { return }
    try {
        $c = Import-Choices $f
        $n = @($script:Catalog | Where-Object { $_.Id -in $c.Ids -and @(Get-Pending $_).Count }).Count
        $text = @(if ($n) { "Not in place here: $n of its $(Format-Count $c.Ids.Count 'choice'). You see them selected on the next page. Nothing changes until you apply them." } else { 'Everything in this file is already set up on this PC, or does not fit it.' })
        if ($c.Weak) { $text += "$($c.Weak) that lower your security were left out." }
        if ($c.Unknown) { $text += "$($c.Unknown) are not known to this version." }
        if ((Show-Ask 'Choices opened' ($text -join "`n") $(if ($n) { 'Show me' } else { 'OK' }) $(if ($n) { 'Cancel' })) -and $n) { Show-Choices $c.Ids }
    } catch { [void](Show-Ask 'That file did not work' $_.Exception.Message 'OK') }
}
function Invoke-Selected($Items) {
    $items = @($Items); if (-not $items.Count -or $script:Busy) { return }
    $page = if ($script:Page -eq 'Home') { 'Clean' } else { $script:Page }
    $names = @($items | Select-Object -First 40 | ForEach-Object { $n = if ($page -eq 'Strip') { Get-Label $_ } else { $_.Name }; "$n$(if ($page -eq 'Clean' -and $_.Size) { ' (' + (Format-Size $_.Size) + ')' })" }); if ($items.Count -gt 40) { $names += "... and $($items.Count - 40) more" }
    $many = if ($items.Count -eq 1) { 'this' } else { "these $($items.Count) things" }
    $note = ''; $pick = $null; $ask = $null
    switch ($page) {
        'Clean' { $title = "Clean $many`?"; $yes = 'Clean now'; if ($items | Where-Object Kind -in 'files', 'winclean', 'delivery', 'bin', 'recent', 'cleanup') { $note = 'Deleted files do not go to the Recycle Bin.' }; if ($items | Where-Object Kind -in 'shortcut', 'msi') { $note = "$note Shortcuts and installer files do.".Trim(); if (-not ($items | Where-Object Kind -in 'files', 'winclean', 'delivery', 'bin', 'recent', 'cleanup')) { $note = 'Files go to the Recycle Bin.' } } }
        'Strip' { $title = "Apply $many`?"; $yes = 'Apply now'; $note = 'Windows makes a restore point first. Removed apps lose the data inside them.' }
        'Back'  { $title = "Add back $many`?"; $yes = 'Add back now'; if ($items | Where-Object Kind -in 'addapp', 'addprogram') { $note = "Apps are downloaded from Microsoft. By continuing you accept their license terms and the Store's terms." } }
        'Tools' {
            switch ($items[0].Targets[0]) {
                'apps'   { Open-Updates; return }
                'access' { Show-Page 'Access'; return }
                'points' { Show-Page 'Points'; return }
                'shred'  { $script:ShredFiles = @(Select-ShredFiles); if (-not $script:ShredFiles) { return } }
                'removeupdate' { $script:UpdateList = @(try { Get-UpdateList } catch { }); if (-not $script:UpdateList) { [void](Show-Ask 'Nothing to remove' 'Windows lists no update that can go.' 'OK'); return } }
                'backupwin' { $script:BackupDrives = @(Get-BackupDrives); if (-not $script:BackupDrives) { [void](Show-Ask 'No drive to save it on' 'This needs a second drive, or a USB drive formatted as NTFS, with more free space than your Windows drive uses.' 'OK'); return } }
            }
            $title = "$($items[0].Name)?"; $names = @($items[0].Note); $yes = 'Run now'
            $note = switch ($items[0].Targets[0]) {
                'dnsserver' { $pick = @(Get-DnsOptions); "This company can see which websites your PC looks up. If sites stop loading, your old setting comes back by itself.$(if ($script:PC.Work) { ' On a company PC, internal sites may stop working.' })" }
                'removeupdate' { $pick = @($script:UpdateList | ForEach-Object Name); $ask = 'Remove which update?', 'Remove now', 'Newest first.'; 'Updates close security holes. Only remove one that causes trouble.' }
                'backupwin' { $pick = @($script:BackupDrives | ForEach-Object { "$($_.Name.TrimEnd('\')) $($_.VolumeLabel) ($(Format-Size $_.AvailableFreeSpace) free)" }); $ask = 'Save the backup on which drive?', 'Start the backup', 'You can keep using this PC, but it is slower.'; 'An older backup of this PC in WindowsImageBackup on that drive can be replaced.' }
                'compact' { $pick = 'Compress them', 'Back to normal size'; $ask = 'Compress the Windows files?', 'Start', 'Takes 10 to 20 minutes.'; 'Opening programs can get a tiny bit slower. Only worth it on a small drive.' }
                'shred' { $names = @("$(Format-Count $script:ShredFiles.Count 'file'), $(Format-Size ($script:ShredFiles | ForEach-Object { (Get-Item -LiteralPath $_ -Force).Length } | Measure-Object -Sum).Sum):") + @($script:ShredFiles | Select-Object -First 40) + @(if ($script:ShredFiles.Count -gt 40) { "... and $($script:ShredFiles.Count - 40) more" }); $yes = 'Delete for good'; Get-ShredNote $script:ShredFiles }
                'icons' { 'Open File Explorer windows close. The taskbar disappears for a moment.' }
                'internet' { "Fixed addresses and DNS servers you set yourself are removed; a backup is saved first. A VPN program may need to be installed again.$(if ($script:PC.Work) { ' Ask your IT department first.' })" }
                'update' { 'The list of past updates in Windows Settings starts empty again. Installed updates stay.' }
            } }
    }
    if ($pick) { if (-not $ask) { $ask = 'Choose a DNS server', 'Use this', 'Used for the connection you are on now.' }; $title, $yes, $names = $ask }
    if (-not (Show-Ask $title ($names -join "`n") $yes 'Cancel' $note $pick)) { return }
    $weak = @(if ($page -eq 'Strip') { $items | Where-Object Level -eq 'Weakens security' })
    if ($weak.Count -and -not (Show-Ask 'This lowers your security' (($weak | ForEach-Object { "$(Get-Label $_): $($_.Note)" }) -join "`n") 'Turn off protection' 'Cancel' 'Only continue if you know why you need this.')) { return }
    $script:Total = [Math]::Max(1, $items.Count); $script:Step = 0
    $report = { param($m) $script:UI.Intro.Text = "Working on: $m"; $script:UI.Intro.Visibility = 'Visible'; $script:UI.Progress.Value = [Math]::Min(100, 100 * $script:Step / $script:Total); $script:Step++; Step-Window -Now }
    Set-Busy $true 'Starting...'
    try {
        if ($page -eq 'Strip') {
            $script:UI.Intro.Text = 'Making a restore point...'; Step-Window -Now
            if (-not (New-RestorePoint) -and -not (Show-Ask 'No restore point could be made' 'System Protection is probably turned off in Windows.' 'Continue anyway' 'Cancel' 'This app still saves its own undo information.')) { return }
            $r = Invoke-Strip $items $report; Add-History "Removed and tweaked: $($items.Count) items" $r.Changed 0
            $head = "$(Format-Count $r.Changed 'change') made"; $text = 'Restart your PC to finish.'
        } elseif ($page -eq 'Back') {
            $r = Invoke-AddBack $items $report; Add-History "Added back: $($items.Count) items" $r.Changed 0
            $head = "$(Format-Count $r.Changed 'thing') added back"; $text = 'Restart your PC to finish.'
        } else {
            $r = Invoke-Clean $items $report
            if ($page -eq 'Clean') { Add-History "Cleaned: $($items.Count) items" $items.Count $r.Freed; $head = if ($r.Freed) { "Freed $(Format-Size $r.Freed)" } else { 'Done' } } else { $head = if ($r.Failed.Count) { 'Did not finish' } else { 'Done' } }
            $text = @($r.Done) -join "`n"
        }
        if ($r.Failed.Count) { $text = (@($text, "`nNeeds a look:") + $r.Failed) -join "`n" }
        [void](Show-Ask $head $text.Trim() 'OK')
    } catch { [void](Show-Ask 'It stopped early' $_.Exception.Message 'OK') }
    finally { if ($page -eq 'Tools') { Set-Busy $false; Show-Page 'Tools' } else { Update-Everything $script:Page $(if ($page -eq 'Clean') { 'clean' } else { 'tweaks' }) } }
}
function Invoke-UndoAll {
    if (-not (Show-Ask 'Undo everything?' 'Puts back every setting, service, task and feature this app changed. Removed apps are listed so you can add them back.' 'Undo everything' 'Cancel')) { return }
    $script:Total = 1; $script:Step = 0; Set-Busy $true 'Undoing...'
    try {
        $r = Invoke-Undo { param($m) $script:UI.Intro.Text = "Undoing: $m"; Step-Window -Now }
        Add-History 'Undid all changes' $r.Restored 0
        $text = @('Restart your PC to finish.') + $r.Manual; if ($r.Failed.Count) { $text += @('', 'Could not undo:') + $r.Failed }
        [void](Show-Ask "$(Format-Count $r.Restored 'change') undone" ($text -join "`n") 'OK')
    } catch { [void](Show-Ask 'It stopped early' $_.Exception.Message 'OK') }
    finally { Update-Everything 'Back' 'tweaks' }
}
function Open-Row($Row) { if ($script:Busy) { return }; if ($script:Page -eq 'Space') { Open-Space $Row.Item } elseif ($script:Page -eq 'Find') { Open-Found $Row.Item } elseif ($script:Page -eq 'Access') { Switch-Access $Row } else { Invoke-Selected $Row.Item } }
function Initialize-Window {
    $script:Form = New-StripWindow; $script:Busy = $false; $script:Many = $false; $u = $script:UI
    foreach ($p in 'Home', 'Clean', 'Strip', 'Back', 'Install', 'Programs', 'Space', 'Tools', 'Settings') {
        $u["Nav$p"].Add_Checked({ if ($script:Busy) { return }; $p = $this.Name.Substring(3); if ($script:CleanStale -and $p -in 'Home', 'Clean') { Update-Everything $p 'clean' } else { Show-Page $p } })
    }
    foreach ($p in 'Home', 'Tools') { $u["Nav$p"].Add_Click({ $p = $this.Name.Substring(3); if (-not $script:Busy -and $script:Page -ne $p -and $script:Page -in 'Updates', 'Access', 'Points', 'Find') { Show-Page $p } }) }
    $u.GoClean.Add_Click({ $script:UI.NavClean.IsChecked = $true }); $u.GoStrip.Add_Click({ $script:UI.NavStrip.IsChecked = $true }); $u.GoBack.Add_Click({ $script:UI.NavBack.IsChecked = $true })
    $u.GoQuick.Add_Click({ Invoke-Selected @($script:CleanItems | Where-Object { $_.Level -eq 'Everyday cleaning' -and $_.Size }) })
    $u.Search.Add_TextChanged({ if ($script:View) { Update-Search } })
    $u.List.Add_SelectionChanged({ if ($script:UI.List.SelectedItem) { Show-Detail $script:UI.List.SelectedItem } })
    $u.List.Add_PreviewKeyDown({ $r = $script:UI.List.SelectedItem; if ($r -and "$($_.Key)" -in 'Space', 'Return') { if ($r.IsTool) { Open-Row $r } else { $r.On = -not $r.On }; $_.Handled = $true } })
    $u.List.Add_MouseLeftButtonUp({ $r = $script:UI.List.SelectedItem; if ($r -and $r.IsTool -and $_.OriginalSource.DataContext -eq $r) { $script:UI.List.SelectedIndex = -1; Open-Row $r } })
    $u.DetailClose.Add_Click({ $script:UI.List.SelectedIndex = -1; Show-Detail $null })
    $u.DetailRun.Add_Click({ if ($script:Current) { Start-Selected $script:Current.Item } })
    $u.Pick.Add_Click({ $want = if ($script:Page -eq 'Clean') { 'Everyday cleaning' } else { 'Recommended' }; Set-Ticks { param($r) $r.Section.Key -eq $want } })
    $u.Clear.Add_Click({ Set-Ticks { $false } })
    $u.Extra.Add_Click({ switch ($script:Page) { 'Strip' { Show-Setups } 'Updates' { Open-Updates } 'Points' { New-Point } } })
    $u.GoSetup.Add_Click({ Show-Setups }); $u.SetLanguage.Add_Click({ Select-Language }); $u.GetNew.Add_Click({ Test-NewVersion }); $u.CompareNew.Add_Click({ Save-Before $script:Facts; Update-Compare })
    $u.FindGo.Add_Click({ Open-Find }); $u.FindBox.Add_TextChanged({ $script:UI.FindHint.Visibility = if ($script:UI.FindBox.Text) { 'Hidden' } else { 'Visible' } }); $u.FindBox.Add_KeyDown({ if ("$($_.Key)" -eq 'Return') { $_.Handled = $true; Open-Find } })
    $u.SpaceUp.Add_Click({ if ($script:Page -eq 'Find') { if ($script:UI.NavHome.IsChecked) { Show-Page 'Home' } else { $script:UI.NavHome.IsChecked = $true } } elseif ($script:Page -ne 'Space') { Show-Page 'Tools' } elseif ($script:SpaceAt) { $script:SpaceAt = $script:SpaceAt.Up; Show-Page 'Space' } })
    $u.Stop.Add_Click({ $script:StopNow = $true })
    $u.GoAgain.Add_Click({ Show-Choices @(Get-CameBack | ForEach-Object Id) })
    $u.ChoiceLoad.Add_Click({ Open-ChoiceFile })
    $u.ChoiceSave.Add_Click({ $f = Select-File -Save; if ($f) { try { Export-Choices $f; [void](Show-Ask 'Choices saved' "$(Format-Count @($script:Choices).Count 'choice') saved in $f. The file holds only a list of option names." 'OK') } catch { [void](Show-Ask 'That did not work' $_.Exception.Message 'OK') } } })
    $u.Run.Add_Click({ if ($script:Page -eq 'Space') { if ($script:SpaceAt) { Open-InExplorer $script:SpaceAt.Path }; return }; Start-Selected @($script:Rows | Where-Object On | ForEach-Object Item) })
    $u.ListOpen.Add_Click({ Open-ProgramList }); $u.ListSave.Add_Click({ Save-ProgramList })
    $u.UndoAll.Add_Click({ Invoke-UndoAll })
    $u.AskYes.Add_Click({ $script:Answer = $true; if ($script:AskFrame) { $script:AskFrame.Continue = $false } }); $u.AskNo.Add_Click({ $script:Answer = $false; if ($script:AskFrame) { $script:AskFrame.Continue = $false } })
    $u.SetDaily.Add_Click({ try { Set-CleanSchedule (-not $script:Daily) } catch { [void](Show-Ask 'That did not work' $_.Exception.Message 'OK') }; Update-Settings })
    $u.KeepAdd.Add_Click({ $d = New-Object Windows.Forms.FolderBrowserDialog -Property @{ Description = 'Choose a folder that is never cleaned' }; if ("$($d.ShowDialog())" -eq 'OK' -and $d.SelectedPath.Length -gt 3) { Save-KeepList (@($script:Keep) + $d.SelectedPath); $script:CleanStale = $true; Update-Settings } })
    $u.GetRules.Add_Click({
        if (-not (Show-Ask 'Download the community rules?' "About 2 MB from github.com/MoscaDotTo/Winapp2. It is a plain text list of cache and log folders." 'Download' 'Cancel')) { return }
        Set-Busy $true; try { Get-CommunityRules; $script:CleanStale = $true } catch { [void](Show-Ask 'The download did not work' $_.Exception.Message 'OK') } finally { Set-Busy $false; Update-Settings }
    })
    $script:Form.Add_PreviewKeyDown({ if ("$($_.Key)" -eq 'Escape' -and $script:AskFrame) { $script:Answer = $false; $script:AskFrame.Continue = $false; $_.Handled = $true } })
    # One unexpected error must not close the window in the middle of something.
    $script:Form.Dispatcher.Add_UnhandledException({ $_.Handled = $true; $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }; $script:Busy = $false; if (-not $script:AskFrame) { Set-Busy $false; [void](Show-Ask 'Something went wrong' $e.Message 'OK') } })
    [WinUlt.Native]::DisableProcessWindowsGhosting()
    $script:Form.Add_Closing({ if ($script:Busy -or $script:AskFrame) { $_.Cancel = $true } })
    $script:Form.Add_ContentRendered({
        if ($script:Started) { return }; $script:Started = $true
        # Started hidden, Windows can hide the first window too. Showing it again works.
        $h = (New-Object Windows.Interop.WindowInteropHelper $script:Form).Handle; [void][WinUlt.Native]::ShowWindow($h, 5); [void][WinUlt.Native]::SetForegroundWindow($h)
        $script:UI.Title.Text = 'Home'; $script:UI.HomePage.Visibility = 'Hidden'; $script:Busy = $true; $script:UI.NavHome.IsChecked = $true
        Update-Everything 'Home'
        if ($script:PC.Work) { [void](Show-Ask 'This PC belongs to a company or school' 'Changes here can break its rules or be put back by them. Ask your IT department first.' 'OK') }
        if ($script:SkipUserSettings) { [void](Show-Ask 'You approved this with another account' 'Settings and files of your own account are left out. Sign in to Windows as an administrator to change those.' 'OK') }
    })
}
function Show-StripWindow { Initialize-Window; [void]$script:Form.ShowDialog(); $script:Form = $null }

Read-KeepList
$script:LeftBehind = @(); $script:Choices = @()
Initialize-Catalog
Initialize-BackCatalog
if ($Load) { return }
if ($Clean) {
    Update-CleanScan 'Everyday cleaning'
    $r = Invoke-Clean $script:CleanItems { param($m) }
    "Freed $(Format-Size $r.Freed)"
    return
}
if ($Preview) {
    Update-Scan
    $script:Catalog | ForEach-Object { $p = @(Get-Pending $_); if ($p.Count) { [pscustomobject]@{ Level = $_.Level; Item = $_.Name; Parts = $p.Count; Change = $_.Note } } } | Format-Table -AutoSize -Wrap
    "`nCan be added back:"
    Get-BackItems | ForEach-Object { $p = @(Get-Missing $_); if ($p.Count) { [pscustomobject]@{ Item = $_.Name; Parts = $p.Count; Kind = $_.Kind } } } | Format-Table -AutoSize
    "`nCan be cleaned:"
    Update-CleanScan
    $script:CleanItems | ForEach-Object { [pscustomobject]@{ Group = $_.Level; Item = $_.Name; Size = $(if ($_.Size) { Format-Size $_.Size }); Change = $_.Note } } | Format-Table -AutoSize -Wrap
    if (-not (Test-Admin)) { 'Not running as admin: old add-ons and apps from other accounts are not listed.' }
    return
}
if ($script:PC.Server -or $script:PC.Build -lt 17763) {
    Add-Type -AssemblyName PresentationFramework
    [void][Windows.MessageBox]::Show('WinUltimate is made for Windows 11 and for Windows 10 version 1809 or newer. Nothing was changed.', 'Bori3Design WinUltimate Utility'); return
}
$signedIn = $script:PC.User
if ($signedIn -and $signedIn -ne [Security.Principal.WindowsIdentity]::GetCurrent().Name) { $script:SkipUserSettings = $true }
if (Test-Path -LiteralPath $script:DataDir) {
    Protect-DataDir
    # The daily cleaning uses its own copy; keep it the same version as this one.
    $copy = Join-Path $script:DataDir 'WinUltimate.ps1'
    if ($PSCommandPath -ne $copy -and (Test-Path -LiteralPath $copy)) { Copy-Item -LiteralPath $PSCommandPath -Destination $copy -Force }
}
try { Start-Questions; Show-StripWindow } catch {
    # Started without a console, so an error has to be shown in a box.
    Add-Type -AssemblyName PresentationFramework; [void][Windows.MessageBox]::Show("WinUltimate had to stop: $($_.Exception.Message)", 'Bori3Design WinUltimate Utility')
}
