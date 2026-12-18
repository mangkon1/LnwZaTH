# LnwZaTH Modern Dark WPF Launcher UI (Round 12)
# Deep obsidian/navy palette (#0B0F19 / #121826 / #1A2234 / #24304A),
# electric blue primary/glow (#2563EB / #3B82F6), warm gold brand accent (#F59E0B).
# Compatible with Windows PowerShell 5.1 (-STA).

function New-WpfBrush([string]$hex) {
    $conv = New-Object System.Windows.Media.BrushConverter
    $br = $conv.ConvertFromString($hex)
    if ($br -and $br.CanFreeze) { $br.Freeze() }
    return $br
}

function Show-AnalyzeDialog([string]$reportText) {
    Initialize-LnwUi
    $dlg = New-DarkForm (T 'ui.step4_act') 760 520
    $dlg.StartPosition = 'CenterScreen'
    $tb = New-Object System.Windows.Forms.TextBox
    $tb.Multiline = $true; $tb.ReadOnly = $true; $tb.ScrollBars = 'Vertical'; $tb.WordWrap = $true
    $tb.Location = & $Pt 18 18; $tb.Size = & $Sz 724 440
    $tb.BackColor = $Theme.Card; $tb.ForeColor = $Theme.Fg; $tb.BorderStyle = 'FixedSingle'
    $tb.Font = New-Object System.Drawing.Font('Consolas', 9.25)
    $tb.Text = $reportText
    $dlg.Controls.Add($tb)
    $okBtn = New-FlatButton $dlg 'OK' 622 470 120 34
    $okBtn.BackColor = $Theme.Accent; $okBtn.ForeColor = [System.Drawing.Color]::White
    $okBtn.Add_Click({ $dlg.Close() })
    [void]$dlg.ShowDialog()
    $dlg.Dispose()
}

# Round 12b: keep each " · "-separated phrase together so a card never breaks "Frame Gen 2x" mid-phrase.
function ConvertTo-LnwPhraseText([string]$text) {
    if (-not $text) { return $text }
    $nb = [string][char]0x00A0
    $dot = [string][char]0x00B7
    $parts = [regex]::Split($text, '\s*' + $dot + '\s*')
    $kept = foreach ($part in $parts) { $part.Trim().Replace(' ', $nb) }
    return (@($kept) -join ($nb + $dot + ' '))
}

function Show-WpfLauncher($cfg, $gpu) {
    Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
    Initialize-LnwUi

    $script:guard = Get-HardwareGuard $gpu $Cpu
    $script:recommended = Get-RecommendedExperience $gpu $script:guard
    if ($cfg['experience'] -notin ($Experiences + 'custom')) { Set-Experience $cfg $script:recommended $gpu $script:guard }
    if ((Update-HeadroomStep $cfg $gpu $script:guard $Cpu).Changed) { Save-Ini $cfg }
    $script:heapLow = $false
    $script:launch = $false
    $script:healthState = 'ok'
    $script:healthFix = 'pccheck'
    $script:expSummary = @{}
    $script:expGroups = @()
    $script:tourStep = 0
    $dot = [string][char]0x00B7

    $fontName = Get-LnwFontFamily
    $xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="LnwZaTH" Width="620" SizeToContent="Height" MaxHeight="820"
        WindowStartupLocation="CenterScreen" WindowStyle="None"
        AllowsTransparency="True" Background="Transparent" ResizeMode="NoResize"
        TextOptions.TextFormattingMode="Ideal" TextOptions.TextRenderingMode="ClearType"
        UseLayoutRounding="True" SnapsToDevicePixels="True">
    <Window.Resources>
        <Style x:Key="HeaderIconBtn" TargetType="Button">
            <Setter Property="Background" Value="Transparent"/>
            <Setter Property="Foreground" Value="#94A3B8"/>
            <Setter Property="BorderThickness" Value="0"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Width" Value="30"/>
            <Setter Property="Height" Value="30"/>
            <Setter Property="FontSize" Value="13"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}" CornerRadius="8">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#1A2234"/>
                                <Setter Property="Foreground" Value="#F8FAFC"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
        <Style x:Key="PillBtn" TargetType="Button">
            <Setter Property="Background" Value="#1A2234"/>
            <Setter Property="Foreground" Value="#E2E8F0"/>
            <Setter Property="BorderBrush" Value="#24304A"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Padding" Value="12,5"/>
            <Setter Property="FontSize" Value="13"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}"
                                BorderBrush="{TemplateBinding BorderBrush}"
                                BorderThickness="{TemplateBinding BorderThickness}"
                                CornerRadius="999" Padding="{TemplateBinding Padding}">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#23304A"/>
                                <Setter TargetName="bd" Property="BorderBrush" Value="#3B82F6"/>
                                <Setter Property="Foreground" Value="#F8FAFC"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
        <Style x:Key="LinkBtn" TargetType="Button">
            <Setter Property="Background" Value="Transparent"/>
            <Setter Property="Foreground" Value="#60A5FA"/>
            <Setter Property="BorderThickness" Value="0"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Padding" Value="6,3"/>
            <Setter Property="FontSize" Value="13.5"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}" CornerRadius="6" Padding="{TemplateBinding Padding}">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#162447"/>
                                <Setter Property="Foreground" Value="#93C5FD"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
        <Style x:Key="PrimaryPillBtn" TargetType="Button">
            <Setter Property="Background" Value="#2563EB"/>
            <Setter Property="Foreground" Value="#F8FAFC"/>
            <Setter Property="BorderBrush" Value="#3B82F6"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}"
                                BorderBrush="{TemplateBinding BorderBrush}"
                                BorderThickness="{TemplateBinding BorderThickness}"
                                CornerRadius="22" Padding="18,10">
                            <Border.Effect>
                                <DropShadowEffect Color="#2563EB" BlurRadius="18" ShadowDepth="0" Opacity="0.45"/>
                            </Border.Effect>
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#3B82F6"/>
                            </Trigger>
                            <Trigger Property="IsEnabled" Value="False">
                                <Setter TargetName="bd" Property="Background" Value="#1E293B"/>
                                <Setter TargetName="bd" Property="BorderBrush" Value="#334155"/>
                                <Setter Property="Foreground" Value="#64748B"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
        <Style x:Key="SecondaryPillBtn" TargetType="Button">
            <Setter Property="Background" Value="#121826"/>
            <Setter Property="Foreground" Value="#E2E8F0"/>
            <Setter Property="BorderBrush" Value="#24304A"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}"
                                BorderBrush="{TemplateBinding BorderBrush}"
                                BorderThickness="{TemplateBinding BorderThickness}"
                                CornerRadius="22" Padding="16,10">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#1A2234"/>
                                <Setter TargetName="bd" Property="BorderBrush" Value="#3B82F6"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
    </Window.Resources>

    <Border x:Name="OuterFrame" Margin="10" Background="#0B0F19" BorderBrush="#24304A" BorderThickness="1" CornerRadius="18">
        <Border.Effect>
            <DropShadowEffect Color="#000000" BlurRadius="22" ShadowDepth="4" Opacity="0.65"/>
        </Border.Effect>
        <Grid x:Name="RootGrid" ClipToBounds="True">
            <!-- Main vertical content -->
            <ScrollViewer VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled">
                <StackPanel Margin="20,14,20,20">

                    <!-- Header bar (draggable) -->
                    <Grid x:Name="HeaderBar" Height="44" Background="Transparent" Margin="0,0,0,12">
                        <Grid.ColumnDefinitions>
                            <ColumnDefinition Width="Auto"/>
                            <ColumnDefinition Width="*"/>
                            <ColumnDefinition Width="Auto"/>
                        </Grid.ColumnDefinitions>
                        <StackPanel Grid.Column="0" Orientation="Horizontal" VerticalAlignment="Center">
                            <Image x:Name="BrandIcon" Width="26" Height="26" Margin="0,0,9,2" RenderOptions.BitmapScalingMode="HighQuality"/>
                            <StackPanel VerticalAlignment="Center">
                                <TextBlock Text="LnwZaTH" FontSize="22" FontWeight="Bold" FontStyle="Italic" Foreground="#F8FAFC" LineHeight="22"/>
                                <Border Height="3" Width="96" HorizontalAlignment="Left" CornerRadius="2" Background="#F59E0B" Margin="0,2,0,0"/>
                            </StackPanel>
                        </StackPanel>
                        <StackPanel Grid.Column="2" Orientation="Horizontal" VerticalAlignment="Center">
                            <Button x:Name="BtnLang" Style="{StaticResource PillBtn}" Content="TH" Padding="10,4" Margin="0,0,6,0" FontWeight="SemiBold"/>
                            <Button x:Name="BtnTour" Style="{StaticResource HeaderIconBtn}" Content="?" FontWeight="Bold" Margin="0,0,2,0"/>
                            <Button x:Name="BtnGear" Style="{StaticResource HeaderIconBtn}" Content="&#x2699;" FontSize="15" Margin="0,0,2,0"/>
                            <Button x:Name="BtnMin" Style="{StaticResource HeaderIconBtn}" Content="&#x2014;" FontSize="12" Margin="0,0,2,0"/>
                            <Button x:Name="BtnClose" Style="{StaticResource HeaderIconBtn}" Content="&#x2715;" FontSize="13"/>
                        </StackPanel>
                    </Grid>

                    <!-- Hero PC Status Card -->
                    <Border x:Name="HeroCard" CornerRadius="14" BorderBrush="#24304A" BorderThickness="1" Padding="16,14" Margin="0,0,0,16">
                        <Border.Background>
                            <LinearGradientBrush StartPoint="0,0" EndPoint="1,1">
                                <GradientStop Color="#16233E" Offset="0"/>
                                <GradientStop Color="#121826" Offset="0.55"/>
                                <GradientStop Color="#0F1523" Offset="1"/>
                            </LinearGradientBrush>
                        </Border.Background>
                        <StackPanel>
                            <Grid Margin="0,0,0,9">
                                <Grid.RowDefinitions>
                                    <RowDefinition Height="Auto"/>
                                    <RowDefinition Height="Auto"/>
                                </Grid.RowDefinitions>
                                <Grid.ColumnDefinitions>
                                    <ColumnDefinition Width="*"/>
                                    <ColumnDefinition Width="Auto"/>
                                </Grid.ColumnDefinitions>
                                <TextBlock x:Name="TxtGpuName" Grid.Row="0" Grid.Column="0" Text="GPU" FontSize="18" FontWeight="SemiBold" Foreground="#F8FAFC" VerticalAlignment="Center" TextTrimming="CharacterEllipsis" Margin="0,0,10,0"/>
                                <Button x:Name="BtnChangeFolder" Grid.Row="0" Grid.Column="1" Style="{StaticResource PillBtn}" VerticalAlignment="Center" Content="Change folder"/>
                                <TextBlock x:Name="TxtPcSpec" Grid.Row="1" Grid.Column="0" Grid.ColumnSpan="2" Text="CPU · RAM" FontSize="13" Foreground="#B6C2D2" Margin="0,4,0,0" TextWrapping="Wrap"/>
                            </Grid>
                            <!-- Health status row -->
                            <Border Background="#0B0F19" BorderBrush="#1E293B" BorderThickness="1" CornerRadius="10" Padding="10,7">
                                <Grid>
                                    <Grid.ColumnDefinitions>
                                        <ColumnDefinition Width="Auto"/>
                                        <ColumnDefinition Width="*"/>
                                        <ColumnDefinition Width="Auto"/>
                                    </Grid.ColumnDefinitions>
                                    <Ellipse x:Name="HealthDot" Grid.Column="0" Width="9" Height="9" Fill="#4ADE80" VerticalAlignment="Center" Margin="0,0,9,0"/>
                                    <TextBlock x:Name="TxtHealth" Grid.Column="1" Text="Ready" FontSize="13.5" Foreground="#E2E8F0" VerticalAlignment="Center" TextWrapping="Wrap"/>
                                    <Button x:Name="BtnHealthFix" Grid.Column="2" Style="{StaticResource LinkBtn}" Content="PC Check" VerticalAlignment="Center" Margin="8,0,0,0"/>
                                </Grid>
                            </Border>
                        </StackPanel>
                    </Border>

                    <!-- Numbered Readiness Checklist -->
                    <Border x:Name="ChecklistSection" Background="Transparent" CornerRadius="12" Padding="2,0,2,2" Margin="0,0,0,14">
                        <StackPanel>
                            <Grid Margin="2,0,2,8">
                                <Grid.ColumnDefinitions>
                                    <ColumnDefinition Width="*"/>
                                    <ColumnDefinition Width="Auto"/>
                                </Grid.ColumnDefinitions>
                                <TextBlock x:Name="TxtReadyTitle" Grid.Column="0" Text="Ready?" FontSize="15" FontWeight="SemiBold" Foreground="#CBD5E1" VerticalAlignment="Center"/>
                                <Button x:Name="BtnReadyPcCheck" Grid.Column="1" Style="{StaticResource LinkBtn}" Content="PC Check"/>
                            </Grid>

                            <Border Background="#121826" BorderBrush="#24304A" BorderThickness="1" CornerRadius="14" Padding="12,6">
                                <StackPanel>
                                    <!-- Row 1: Game folder -->
                                    <Grid Margin="0,6">
                                        <Grid.ColumnDefinitions>
                                            <ColumnDefinition Width="26"/>
                                            <ColumnDefinition Width="124"/>
                                            <ColumnDefinition Width="*"/>
                                            <ColumnDefinition Width="Auto"/>
                                        </Grid.ColumnDefinitions>
                                        <Border x:Name="Badge1" Grid.Column="0" Width="22" Height="22" CornerRadius="11" Background="#1A2234" BorderBrush="#3B82F6" BorderThickness="1">
                                            <TextBlock Text="1" FontSize="12" FontWeight="Bold" Foreground="#93C5FD" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                                        </Border>
                                        <TextBlock x:Name="LblStep1" Grid.Column="1" Text="Game folder" FontSize="13.5" Foreground="#B6C2D2" VerticalAlignment="Center" Margin="8,0,6,0"/>
                                        <TextBlock x:Name="ValStep1" Grid.Column="2" Text="Not set" FontSize="13.5" Foreground="#F8FAFC" VerticalAlignment="Center" TextTrimming="CharacterEllipsis" Margin="0,0,6,0"/>
                                        <Button x:Name="ActStep1" Grid.Column="3" Style="{StaticResource LinkBtn}" Content="Choose"/>
                                    </Grid>
                                    <Border Height="1" Background="#1C263B"/>

                                    <!-- Row 2: PC profile -->
                                    <Grid Margin="0,6">
                                        <Grid.ColumnDefinitions>
                                            <ColumnDefinition Width="26"/>
                                            <ColumnDefinition Width="124"/>
                                            <ColumnDefinition Width="*"/>
                                            <ColumnDefinition Width="Auto"/>
                                        </Grid.ColumnDefinitions>
                                        <Border x:Name="Badge2" Grid.Column="0" Width="22" Height="22" CornerRadius="11" Background="#1A2234" BorderBrush="#3B82F6" BorderThickness="1">
                                            <TextBlock Text="2" FontSize="12" FontWeight="Bold" Foreground="#93C5FD" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                                        </Border>
                                        <TextBlock x:Name="LblStep2" Grid.Column="1" Text="PC profile" FontSize="13.5" Foreground="#B6C2D2" VerticalAlignment="Center" Margin="8,0,6,0"/>
                                        <TextBlock x:Name="ValStep2" Grid.Column="2" Text="Auto" FontSize="13.5" Foreground="#F8FAFC" VerticalAlignment="Center" TextTrimming="CharacterEllipsis" Margin="0,0,6,0"/>
                                        <Button x:Name="ActStep2" Grid.Column="3" Style="{StaticResource LinkBtn}" Content="PC Check"/>
                                    </Grid>
                                    <Border Height="1" Background="#1C263B"/>

                                    <!-- Row 3: Steady frame pacing -->
                                    <Grid Margin="0,6">
                                        <Grid.ColumnDefinitions>
                                            <ColumnDefinition Width="26"/>
                                            <ColumnDefinition Width="124"/>
                                            <ColumnDefinition Width="*"/>
                                            <ColumnDefinition Width="Auto"/>
                                        </Grid.ColumnDefinitions>
                                        <Border x:Name="Badge3" Grid.Column="0" Width="22" Height="22" CornerRadius="11" Background="#1A2234" BorderBrush="#3B82F6" BorderThickness="1">
                                            <TextBlock Text="3" FontSize="12" FontWeight="Bold" Foreground="#93C5FD" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                                        </Border>
                                        <TextBlock x:Name="LblStep3" Grid.Column="1" Text="Frame pacing" FontSize="13.5" Foreground="#B6C2D2" VerticalAlignment="Center" Margin="8,0,6,0"/>
                                        <TextBlock x:Name="ValStep3" Grid.Column="2" Text="Precise" FontSize="13.5" Foreground="#F8FAFC" VerticalAlignment="Center" TextTrimming="CharacterEllipsis" Margin="0,0,6,0"/>
                                        <Button x:Name="ActStep3" Grid.Column="3" Style="{StaticResource LinkBtn}" Content="Tune"/>
                                    </Grid>
                                    <Border Height="1" Background="#1C263B"/>

                                    <!-- Row 4: Performance log -->
                                    <Grid Margin="0,6">
                                        <Grid.ColumnDefinitions>
                                            <ColumnDefinition Width="26"/>
                                            <ColumnDefinition Width="124"/>
                                            <ColumnDefinition Width="*"/>
                                            <ColumnDefinition Width="Auto"/>
                                        </Grid.ColumnDefinitions>
                                        <Border x:Name="Badge4" Grid.Column="0" Width="22" Height="22" CornerRadius="11" Background="#1A2234" BorderBrush="#3B82F6" BorderThickness="1">
                                            <TextBlock Text="4" FontSize="12" FontWeight="Bold" Foreground="#93C5FD" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                                        </Border>
                                        <TextBlock x:Name="LblStep4" Grid.Column="1" Text="Perf log" FontSize="13.5" Foreground="#B6C2D2" VerticalAlignment="Center" Margin="8,0,6,0"/>
                                        <TextBlock x:Name="ValStep4" Grid.Column="2" Text="Ready" FontSize="13.5" Foreground="#F8FAFC" VerticalAlignment="Center" TextTrimming="CharacterEllipsis" Margin="0,0,6,0"/>
                                        <Button x:Name="ActStep4" Grid.Column="3" Style="{StaticResource LinkBtn}" Content="Analyze"/>
                                    </Grid>
                                </StackPanel>
                            </Border>
                        </StackPanel>
                    </Border>

                    <!-- Experience Mode Selector -->
                    <Border x:Name="ExpSection" Background="Transparent" CornerRadius="12" Padding="2,0,2,2" Margin="0,0,0,16">
                        <StackPanel>
                            <TextBlock x:Name="TxtExpTitle" Text="Experience mode" FontSize="15" FontWeight="SemiBold" Foreground="#CBD5E1" Margin="2,0,0,8"/>
                            <UniformGrid x:Name="ExpGrid" Rows="1" Columns="3"/>
                            <TextBlock x:Name="TxtExpNote" Text="" FontSize="12.5" Foreground="#94A3B8" Margin="2,7,2,0" TextWrapping="Wrap"/>
                        </StackPanel>
                    </Border>

                    <!-- Bottom Pill CTA Bar -->
                    <Grid x:Name="CtaBar">
                        <Grid.ColumnDefinitions>
                            <ColumnDefinition Width="*"/>
                            <ColumnDefinition Width="10"/>
                            <ColumnDefinition Width="Auto"/>
                        </Grid.ColumnDefinitions>
                        <Button x:Name="BtnPlay" Grid.Column="0" Style="{StaticResource PrimaryPillBtn}" MinHeight="56">
                            <StackPanel HorizontalAlignment="Center">
                                <TextBlock x:Name="TxtPlayLabel" Text="PLAY" FontSize="18" FontWeight="Bold" HorizontalAlignment="Center"/>
                                <TextBlock x:Name="TxtPlaySub" Text="" FontSize="12.5" Foreground="#DBEAFE" HorizontalAlignment="Center" Margin="0,1,0,0" TextTrimming="CharacterEllipsis"/>
                            </StackPanel>
                        </Button>
                        <Button x:Name="BtnAdv" Grid.Column="2" Style="{StaticResource SecondaryPillBtn}" MinWidth="112" MinHeight="56">
                            <StackPanel Orientation="Horizontal" HorizontalAlignment="Center" VerticalAlignment="Center">
                                <TextBlock Text="&#x2699;" FontSize="15" Margin="0,0,6,0" VerticalAlignment="Center"/>
                                <TextBlock x:Name="TxtAdvLabel" Text="Advanced" FontSize="14.5" FontWeight="SemiBold" VerticalAlignment="Center"/>
                            </StackPanel>
                        </Button>
                    </Grid>

                </StackPanel>
            </ScrollViewer>

            <!-- Interactive Guided Tour Spotlight Overlay -->
            <Grid x:Name="TourOverlay" Visibility="Collapsed" Background="#B0060A14">
                <Canvas x:Name="TourCanvas" IsHitTestVisible="False">
                    <Border x:Name="TourRing" BorderBrush="#3B82F6" BorderThickness="2" CornerRadius="14" Background="#162563EB">
                        <Border.Effect>
                            <DropShadowEffect Color="#3B82F6" BlurRadius="20" ShadowDepth="0" Opacity="0.85"/>
                        </Border.Effect>
                    </Border>
                </Canvas>
                <Border x:Name="TourCard" Width="390" HorizontalAlignment="Center" VerticalAlignment="Center"
                        Background="#121826" BorderBrush="#2563EB" BorderThickness="1.5" CornerRadius="14" Padding="18,16">
                    <Border.Effect>
                        <DropShadowEffect Color="#000000" BlurRadius="26" ShadowDepth="6" Opacity="0.8"/>
                    </Border.Effect>
                    <StackPanel>
                        <TextBlock x:Name="TourCounter" Text="1/5" FontSize="12.5" FontWeight="SemiBold" Foreground="#60A5FA" Margin="0,0,0,4"/>
                        <TextBlock x:Name="TourTitle" Text="Title" FontSize="17" FontWeight="Bold" Foreground="#F8FAFC" Margin="0,0,0,6"/>
                        <TextBlock x:Name="TourBody" Text="Body" FontSize="13.5" Foreground="#D6DEE9" TextWrapping="Wrap" LineHeight="21" Margin="0,0,0,14"/>
                        <Grid>
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="Auto"/>
                                <ColumnDefinition Width="Auto"/>
                            </Grid.ColumnDefinitions>
                            <Button x:Name="BtnTourSkip" Grid.Column="0" HorizontalAlignment="Left" Style="{StaticResource LinkBtn}" Foreground="#94A3B8" Content="Skip tour"/>
                            <Button x:Name="BtnTourBack" Grid.Column="1" Style="{StaticResource PillBtn}" Content="Back" Margin="0,0,8,0"/>
                            <Button x:Name="BtnTourNext" Grid.Column="2" Style="{StaticResource PillBtn}" Background="#2563EB" BorderBrush="#3B82F6" Foreground="#F8FAFC" FontWeight="SemiBold" Content="Next"/>
                        </Grid>
                    </StackPanel>
                </Border>
            </Grid>
        </Grid>
    </Border>
</Window>
"@

    $reader = New-Object System.Xml.XmlNodeReader ([xml]$xaml)
    $win = [Windows.Markup.XamlReader]::Load($reader)
    try { $win.FontFamily = Get-LnwWpfFontFamily } catch { }
    $win.Language = [System.Windows.Markup.XmlLanguage]::GetLanguage($(if ((Get-LnwLanguage) -eq 'th') { 'th-TH' } else { 'en-US' }))

    # Wire custom LnwZaTH.ico to window, taskbar, and brand badge
    $icoFile = Join-Path $Root 'assets\LnwZaTH.ico'
    $pngFile = Join-Path $Root 'assets\LnwZaTH-icon.png'
    if (Test-Path -LiteralPath $icoFile) {
        try {
            $bmpIco = New-Object System.Windows.Media.Imaging.BitmapImage
            $bmpIco.BeginInit(); $bmpIco.UriSource = New-Object System.Uri($icoFile); $bmpIco.CacheOption = 'OnLoad'; $bmpIco.EndInit()
            $win.Icon = $bmpIco
        } catch { }
    }
    $elBrandIcon = $win.FindName('BrandIcon')
    $badgePath = if (Test-Path -LiteralPath $pngFile) { $pngFile } elseif (Test-Path -LiteralPath $icoFile) { $icoFile } else { $null }
    if ($badgePath) {
        try {
            $bmpBadge = New-Object System.Windows.Media.Imaging.BitmapImage
            $bmpBadge.BeginInit(); $bmpBadge.UriSource = New-Object System.Uri($badgePath); $bmpBadge.CacheOption = 'OnLoad'; $bmpBadge.EndInit()
            $elBrandIcon.Source = $bmpBadge
        } catch { }
    }

    # Grab named elements
    $elHeader     = $win.FindName('HeaderBar')
    $elBtnLang    = $win.FindName('BtnLang')
    $elBtnTour    = $win.FindName('BtnTour')
    $elBtnGear    = $win.FindName('BtnGear')
    $elBtnMin     = $win.FindName('BtnMin')
    $elBtnClose   = $win.FindName('BtnClose')
    $elHeroCard   = $win.FindName('HeroCard')
    $elTxtGpu     = $win.FindName('TxtGpuName')
    $elTxtSpec    = $win.FindName('TxtPcSpec')
    $elBtnChDir   = $win.FindName('BtnChangeFolder')
    $elHealthDot  = $win.FindName('HealthDot')
    $elTxtHealth  = $win.FindName('TxtHealth')
    $elBtnHFix    = $win.FindName('BtnHealthFix')
    $elChkSec     = $win.FindName('ChecklistSection')
    $elTxtReady   = $win.FindName('TxtReadyTitle')
    $elBtnReadyPc = $win.FindName('BtnReadyPcCheck')
    $elBadge1     = $win.FindName('Badge1'); $elLbl1 = $win.FindName('LblStep1'); $elVal1 = $win.FindName('ValStep1'); $elAct1 = $win.FindName('ActStep1')
    $elBadge2     = $win.FindName('Badge2'); $elLbl2 = $win.FindName('LblStep2'); $elVal2 = $win.FindName('ValStep2'); $elAct2 = $win.FindName('ActStep2')
    $elBadge3     = $win.FindName('Badge3'); $elLbl3 = $win.FindName('LblStep3'); $elVal3 = $win.FindName('ValStep3'); $elAct3 = $win.FindName('ActStep3')
    $elBadge4     = $win.FindName('Badge4'); $elLbl4 = $win.FindName('LblStep4'); $elVal4 = $win.FindName('ValStep4'); $elAct4 = $win.FindName('ActStep4')
    $elExpSec     = $win.FindName('ExpSection')
    $elTxtExpT    = $win.FindName('TxtExpTitle')
    $elExpGrid    = $win.FindName('ExpGrid')
    $elTxtExpNote = $win.FindName('TxtExpNote')
    $elCtaBar     = $win.FindName('CtaBar')
    $elBtnPlay    = $win.FindName('BtnPlay')
    $elTxtPlay    = $win.FindName('TxtPlayLabel')
    $elTxtPlaySub = $win.FindName('TxtPlaySub')
    $elBtnAdv     = $win.FindName('BtnAdv')
    $elTxtAdv     = $win.FindName('TxtAdvLabel')
    $elTourOv     = $win.FindName('TourOverlay')
    $elTourRing   = $win.FindName('TourRing')
    $elTourCard   = $win.FindName('TourCard')
    $elTourCnt    = $win.FindName('TourCounter')
    $elTourTitle  = $win.FindName('TourTitle')
    $elTourBody   = $win.FindName('TourBody')
    $elTourSkip   = $win.FindName('BtnTourSkip')
    $elTourBack   = $win.FindName('BtnTourBack')
    $elTourNext   = $win.FindName('BtnTourNext')

    $brBlue     = New-WpfBrush '#2563EB'
    $brBlueHi   = New-WpfBrush '#3B82F6'
    $brCard     = New-WpfBrush '#121826'
    $brCardSel  = New-WpfBrush '#162447'
    $brCtrl     = New-WpfBrush '#1A2234'
    $brLine     = New-WpfBrush '#24304A'
    $brFg       = New-WpfBrush '#F8FAFC'
    $brMuted    = New-WpfBrush '#A9B6C8'
    $brLightBlu = New-WpfBrush '#93C5FD'
    $brGold     = New-WpfBrush '#F59E0B'
    $brOk       = New-WpfBrush '#4ADE80'
    $brWarn     = New-WpfBrush '#FBBF24'
    $brBad      = New-WpfBrush '#F87171'

    $setBadge = {
        param($badgeEl, [bool]$isReady)
        if ($isReady) {
            $badgeEl.Background = $brBlue; $badgeEl.BorderBrush = $brBlueHi
            $badgeEl.Child.Foreground = $brFg
        } else {
            $badgeEl.Background = $brCtrl; $badgeEl.BorderBrush = $brLine
            $badgeEl.Child.Foreground = $brLightBlu
        }
    }

    $tourSteps = @(
        @{ Target = $elHeroCard; Title = 'tour.s1_title'; Body = 'tour.s1_body'; CardPos = 'Bottom' },
        @{ Target = $elChkSec;   Title = 'tour.s2_title'; Body = 'tour.s2_body'; CardPos = 'Bottom' },
        @{ Target = $elExpSec;   Title = 'tour.s3_title'; Body = 'tour.s3_body'; CardPos = 'Top' },
        @{ Target = $elBtnAdv;   Title = 'tour.s4_title'; Body = 'tour.s4_body'; CardPos = 'Top' },
        @{ Target = $elBtnPlay;  Title = 'tour.s5_title'; Body = 'tour.s5_body'; CardPos = 'Top' }
    )

    $updateTour = {
        $idx = [int]$script:tourStep
        if ($idx -lt 0 -or $idx -ge $tourSteps.Count) { $elTourOv.Visibility = 'Collapsed'; return }
        $stepInfo = $tourSteps[$idx]
        $elTourOv.Visibility = 'Visible'
        $elTourCnt.Text = '{0}/{1}' -f ($idx + 1), $tourSteps.Count
        $elTourTitle.Text = T $stepInfo.Title
        $elTourBody.Text = T $stepInfo.Body
        $elTourSkip.Content = T 'tour.skip'
        $elTourBack.Content = T 'tour.back'
        $elTourBack.Visibility = if ($idx -eq 0) { 'Collapsed' } else { 'Visible' }
        $elTourNext.Content = if ($idx -eq ($tourSteps.Count - 1)) { T 'tour.done' } else { T 'tour.next' }
        $elTourCard.VerticalAlignment = if ($stepInfo.CardPos -eq 'Top') { 'Top' } else { 'Bottom' }
        $elTourCard.Margin = if ($stepInfo.CardPos -eq 'Top') { New-Object System.Windows.Thickness(0, 74, 0, 0) } else { New-Object System.Windows.Thickness(0, 0, 0, 34) }
        $win.UpdateLayout()
        try {
            $tgt = $stepInfo.Target
            $ringPos = $tgt.TransformToAncestor($win.FindName('RootGrid')).Transform((New-Object System.Windows.Point(0, 0)))
            [System.Windows.Controls.Canvas]::SetLeft($elTourRing, [math]::Max(4, $ringPos.X - 4))
            [System.Windows.Controls.Canvas]::SetTop($elTourRing, [math]::Max(4, $ringPos.Y - 4))
            $elTourRing.Width = [math]::Max(20, $tgt.ActualWidth + 8)
            $elTourRing.Height = [math]::Max(20, $tgt.ActualHeight + 8)
            $elTourRing.Visibility = 'Visible'
        } catch {
            $elTourRing.Visibility = 'Collapsed'
        }
    }

    $closeTour = {
        $elTourOv.Visibility = 'Collapsed'
        $cfg['tour_seen'] = '1'
        try { Save-Ini $cfg } catch { }
    }

    $refreshMain = {
        $langNow = Get-LnwLanguage
        $elBtnLang.Content = if ($langNow -eq 'th') { 'TH / EN' } else { 'EN / TH' }
        $elBtnLang.ToolTip  = T 'ui.tip_lang'
        $elBtnTour.ToolTip  = T 'ui.tip_tour'
        $elBtnGear.ToolTip  = T 'ui.tip_adv'
        $elBtnMin.ToolTip   = T 'ui.tip_min'
        $elBtnClose.ToolTip = T 'ui.tip_close'

        # Hero hardware line
        $gpuLabel = if ($gpu.VramGB -gt 0) { '{0} ({1} GB)' -f $gpu.Name, $gpu.VramGB } else { $gpu.Name }
        $elTxtGpu.Text = $gpuLabel
        $specParts = @('{0} ({1}C/{2}T)' -f $Cpu.Name, $Cpu.Cores, $Cpu.Threads; 'RAM {0} GB' -f $Cpu.RamGB)
        if ($gpu.Monitor) { $specParts += [string]$gpu.Monitor }
        $elTxtSpec.Text = ($specParts -join "  $dot  ")

        # Folder state
        $gd = [string]$cfg['game_dir']
        $okGame = Test-GameDir $gd
        $elBtnChDir.Content = if ($gd) { T 'main.change_folder' } else { T 'main.pick_folder' }

        # Checklist headers & rows
        $elTxtReady.Text = T 'ui.ready_title'
        $elBtnReadyPc.Content = T 'ui.ready_pccheck'

        # Row 1: Game folder
        $elLbl1.Text = T 'ui.step1_name'
        $elVal1.Text = if ($okGame) { $gd } elseif ($gd) { T 'game.missing' $GameExeName } else { T 'ui.step1_unset' }
        $elVal1.Foreground = if ($okGame) { $brFg } elseif ($gd) { $brBad } else { $brMuted }
        $elAct1.Content = T 'ui.step1_act'
        & $setBadge $elBadge1 $okGame

        # Row 2: PC profile
        $elLbl2.Text = T 'ui.step2_name'
        $vendorTag = if ($gpu.IsNvidia) { if (Test-DlssDll) { 'NVIDIA · DLSS' } else { 'NVIDIA · FSR' } } else { if (Test-FsrDlls) { 'AMD · FSR' } else { 'AMD · Native' } }
        $elVal2.Text = '{0}  {2}  {1}' -f $vendorTag, $cfg['preset'], $dot
        $elAct2.Content = T 'ui.step2_act'
        & $setBadge $elBadge2 ($script:guard.Level -eq 'ok')

        # Row 3: Steady frame pacing
        $elLbl3.Text = T 'ui.step3_name'
        $planNow = Get-FpsPlan $cfg['max_fps'] $cfg['fps_mode'] $cfg['frame_generation'] 'auto' $cfg['preset']
        $fpsText = if ($planNow -and $planNow.Target) { '{0} FPS' -f $planNow.Target } else { '{0} FPS' -f $cfg['max_fps'] }
        $preciseOn = ($cfg['precise_pacing'] -ne '0')
        $elVal3.Text = if ($preciseOn) { T 'ui.pacing_precise' $fpsText } else { T 'ui.pacing_std' $fpsText }
        $elAct3.Content = T 'ui.step3_act'
        & $setBadge $elBadge3 $true

        # Row 4: Performance log
        $elLbl4.Text = T 'ui.step4_name'
        $lastSes = Get-LastSession
        $perfOn = ($cfg['perf_log'] -ne 'off' -and $cfg['perf_log'] -ne '0')
        $elVal4.Text = if ($lastSes) { T 'ui.step4_ready' } elseif ($perfOn) { T 'ui.step4_none' } else { T 'ui.step4_off' }
        $elVal4.Foreground = if ($lastSes) { $brOk } else { $brMuted }
        $elAct4.Content = T 'ui.step4_act'
        & $setBadge $elBadge4 ([bool]$lastSes)

        # Experience cards (preserving deduplication via Get-ExperienceGroups)
        $script:expSummary = @{}
        foreach ($expKey in $Experiences) { try { $script:expSummary[$expKey] = Get-ExperienceSummary $expKey $cfg $gpu $script:guard $Cpu } catch { } }
        $isCustom = ($cfg['experience'] -eq 'custom')
        if ($isCustom) { $elTxtExpNote.Text = T 'main.custom_note'; $elTxtExpNote.Foreground = $brWarn }
        elseif ($bnLine = Get-BottleneckLine $cfg $gpu $script:guard $Cpu) { $elTxtExpNote.Text = $bnLine; $elTxtExpNote.Foreground = $brLightBlu }
        elseif ($script:guard.CpuLimited) { $elTxtExpNote.Text = T 'main.cpu_limited'; $elTxtExpNote.Foreground = $brMuted }
        else { $elTxtExpNote.Text = '' }
        $elTxtExpNote.Visibility = if ($elTxtExpNote.Text) { 'Visible' } else { 'Collapsed' }

        $rawGrps = Get-ExperienceGroups $cfg $gpu $script:guard $Cpu
        if ($rawGrps -is [array] -and $rawGrps.Count -eq 1 -and ($rawGrps[0] -is [System.Collections.IList])) { $rawGrps = $rawGrps[0] }
        $script:expGroups = @($rawGrps)
        $nGrp = $script:expGroups.Count
        if ($cfg['experience'] -in $Experiences) {
            foreach ($grpItem in $script:expGroups) {
                if ($cfg['experience'] -in $grpItem.Exps -and $cfg['experience'] -ne $grpItem.Exp) { $cfg['experience'] = $grpItem.Exp }
            }
        }
        if ($nGrp -eq 1 -and $cfg['experience'] -ne 'custom' -and $cfg['experience'] -ne $script:expGroups[0].Exp) {
            Set-Experience $cfg $script:expGroups[0].Exp $gpu $script:guard
        }
        $elTxtExpT.Text = if ($nGrp -eq 1) { T 'ui.exp_title_one' } else { T 'ui.exp_title' }
        $elExpGrid.Children.Clear()
        $elExpGrid.Columns = [math]::Max(1, $nGrp)

        for ($idx = 0; $idx -lt $nGrp; $idx++) {
            $grp = $script:expGroups[$idx]
            $isSel = (-not $isCustom) -and ($cfg['experience'] -in $grp.Exps)
            $isRec = ($script:recommended -in $grp.Exps)
            $sumObj = $script:expSummary[$grp.Exp]

            $cardBd = New-Object System.Windows.Controls.Border
            $cardBd.CornerRadius = New-Object System.Windows.CornerRadius(12)
            $cardBd.BorderThickness = New-Object System.Windows.Thickness($(if ($isSel) { 1.8 } else { 1 }))
            $cardBd.Background = if ($isSel) { $brCardSel } else { $brCard }
            $cardBd.BorderBrush = if ($isSel) { $brBlueHi } else { $brLine }
            $cardBd.Padding = New-Object System.Windows.Thickness(12, 10, 12, 10)
            $rightGap = if ($idx -lt ($nGrp - 1)) { 8 } else { 0 }
            $cardBd.Margin = New-Object System.Windows.Thickness(0, 0, $rightGap, 0)
            $cardBd.Cursor = if ($nGrp -eq 1) { [System.Windows.Input.Cursors]::Arrow } else { [System.Windows.Input.Cursors]::Hand }
            $cardBd.Tag = $grp.Exp

            $sp = New-Object System.Windows.Controls.StackPanel
            if ($isRec) {
                $recPill = New-Object System.Windows.Controls.Border
                $recPill.Background = New-WpfBrush '#2B2110'
                $recPill.BorderBrush = $brGold
                $recPill.BorderThickness = New-Object System.Windows.Thickness(1)
                $recPill.CornerRadius = New-Object System.Windows.CornerRadius(6)
                $recPill.Padding = New-Object System.Windows.Thickness(7, 1, 7, 1)
                $recPill.HorizontalAlignment = 'Left'
                $recPill.Margin = New-Object System.Windows.Thickness(0, 0, 0, 5)
                $recTxt = New-Object System.Windows.Controls.TextBlock
                $recTxt.Text = T 'ui.exp_rec_badge'
                $recTxt.FontSize = 11.5; $recTxt.FontWeight = 'SemiBold'; $recTxt.Foreground = $brGold
                $recPill.Child = $recTxt
                [void]$sp.Children.Add($recPill)
            }
            $tTitle = New-Object System.Windows.Controls.TextBlock
            $tTitle.Text = T $grp.Title
            $tTitle.FontSize = 15; $tTitle.FontWeight = 'SemiBold'; $tTitle.Foreground = $brFg
            [void]$sp.Children.Add($tTitle)

            if ($sumObj) {
                $tLine1 = New-Object System.Windows.Controls.TextBlock
                $tLine1.Text = ConvertTo-LnwPhraseText $sumObj.Line1
                $tLine1.FontSize = 12.75; $tLine1.Foreground = $brLightBlu; $tLine1.Margin = New-Object System.Windows.Thickness(0, 4, 0, 0)
                $tLine1.TextWrapping = 'Wrap'
                [void]$sp.Children.Add($tLine1)

                $tLine2 = New-Object System.Windows.Controls.TextBlock
                $tLine2.Text = ConvertTo-LnwPhraseText $sumObj.Line2
                $tLine2.FontSize = 12.25; $tLine2.Foreground = New-WpfBrush '#B6C2D2'; $tLine2.Margin = New-Object System.Windows.Thickness(0, 2, 0, 0)
                $tLine2.TextWrapping = 'Wrap'
                [void]$sp.Children.Add($tLine2)
            }
            $cardBd.Child = $sp
            $cardBd.Add_MouseLeftButtonUp({
                param($sender, $ev)
                $chosen = [string]$sender.Tag
                if ($chosen) {
                    Set-Experience $cfg $chosen $gpu $script:guard
                    try { Save-Ini $cfg } catch { }
                    & $refreshMain
                }
            })
            [void]$elExpGrid.Children.Add($cardBd)
        }

        # Health summary
        $exePath = Find-Exe
        $script:healthFix = 'pccheck'
        if (-not $exePath) { $script:healthState = 'fail'; $elTxtHealth.Text = T 'health.no_exe' }
        elseif ($script:guard.Level -eq 'unsupported') { $script:healthState = 'fail'; $elTxtHealth.Text = T 'health.unsupported' $gpu.Name }
        elseif ($script:guard.Level -ne 'ok') { $script:healthState = 'warn'; $elTxtHealth.Text = T 'health.weak' }
        elseif (-not $okGame) { $script:healthState = 'warn'; $elTxtHealth.Text = T 'health.no_game'; $script:healthFix = 'folder' }
        elseif ($script:heapLow) { $script:healthState = 'warn'; $elTxtHealth.Text = T 'health.heap' (Get-NvHeapWanted $gpu); $script:healthFix = 'heap' }
        elseif ($gpu.IsNvidia -and -not (Test-DlssDll)) { $script:healthState = 'warn'; $elTxtHealth.Text = T 'health.no_dlss' }
        elseif (-not $gpu.IsNvidia -and -not (Test-FsrDlls)) { $script:healthState = 'warn'; $elTxtHealth.Text = T 'health.no_fsr' }
        else { $script:healthState = 'ok'; $elTxtHealth.Text = T 'health.ok' }
        $elHealthDot.Fill = switch ($script:healthState) { 'ok' { $brOk } 'fail' { $brBad } default { $brWarn } }
        $elBtnHFix.Content = switch ($script:healthFix) { 'folder' { T 'main.pick_folder' } 'heap' { T 'health.fix_heap' } default { T 'btn.pc_check' } }

        # Bottom CTA
        $elTxtPlay.Text = T 'ui.btn_play'
        $elTxtAdv.Text = T 'ui.btn_advanced'
        $elBtnPlay.IsEnabled = $okGame -and [bool]$exePath
        $curSum = if ($isCustom) { Get-ExperienceSummary 'custom' $cfg $gpu $script:guard $Cpu } else { $script:expSummary[$cfg['experience']] }
        $elTxtPlaySub.Text = if (-not $exePath) { T 'status.no_exe' } elseif (-not $okGame) { T 'status.pick_folder' } elseif ($curSum) { '{0}  {2}  {1}' -f $curSum.Line1, $curSum.Line2, $dot } else { '' }
    }

    # Reusable actions
    $pickFolderAct = {
        $selDir = Show-ImportGame $null ([string]$cfg['game_dir'])
        if ($selDir) { $cfg['game_dir'] = $selDir; try { Save-Ini $cfg } catch { } }
        & $refreshMain
    }
    $openAdvAct = {
        $win.Cursor = [System.Windows.Input.Cursors]::Wait
        try { Show-Advanced $cfg $gpu $null } finally { $win.Cursor = [System.Windows.Input.Cursors]::Arrow }
        & $refreshMain
    }
    $openPcCheckAct = {
        if (Show-PcCheck $null ([string]$cfg['game_dir'])) { $script:heapLow = $false }
        & $refreshMain
    }
    $runAnalyzeAct = {
        $lastSes = Get-LastSession
        if ($lastSes) {
            try {
                $report = (Invoke-Analyzer $lastSes | Out-String)
                Show-AnalyzeDialog $report
            } catch {
                [void][System.Windows.Forms.MessageBox]::Show($_.Exception.Message, 'LnwZaTH', 'OK', 'Warning')
            }
        } else {
            & $openAdvAct
        }
    }

    # Event bindings
    $elHeader.Add_MouseLeftButtonDown({
        param($sender, $ev)
        if ($ev.ButtonState -eq [System.Windows.Input.MouseButtonState]::Pressed) { try { $win.DragMove() } catch { } }
    })
    $elBtnMin.Add_Click({ $win.WindowState = 'Minimized' })
    $elBtnClose.Add_Click({ $win.Close() })
    $elBtnLang.Add_Click({
        $nextLang = if ((Get-LnwLanguage) -eq 'th') { 'en' } else { 'th' }
        [void](Set-LnwLanguage $nextLang)
        $cfg['language'] = $nextLang
        try { Save-Ini $cfg } catch { }
        Update-Bindings
        & $refreshMain
        if ($elTourOv.Visibility -eq 'Visible') { & $updateTour }
    })
    $elBtnTour.Add_Click({ $script:tourStep = 0; & $updateTour })
    $elBtnGear.Add_Click({ & $openAdvAct })
    $elBtnAdv.Add_Click({ & $openAdvAct })
    $elBtnChDir.Add_Click({ & $pickFolderAct })
    $elBtnReadyPc.Add_Click({ & $openPcCheckAct })
    $elAct1.Add_Click({ & $pickFolderAct })
    $elAct2.Add_Click({ & $openPcCheckAct })
    $elAct3.Add_Click({ & $openAdvAct })
    $elAct4.Add_Click({ & $runAnalyzeAct })
    $elBtnHFix.Add_Click({
        switch ($script:healthFix) {
            'folder' { & $pickFolderAct }
            'heap' {
                $exeNow = Find-Exe
                if ($exeNow) {
                    $okHeap = Set-NvShaderHeap $exeNow ([int](Get-NvHeapWanted $gpu))
                    if ($okHeap) { $script:heapLow = $false }
                    [void][System.Windows.Forms.MessageBox]::Show($(if ($okHeap) { T 'pc.heap_done' (Get-NvHeapWanted $gpu) } else { T 'pc.heap_failed' (Get-NvHeapWanted $gpu) $exeNow }), 'LnwZaTH', 'OK', $(if ($okHeap) { 'Information' } else { 'Warning' }))
                }
                & $refreshMain
            }
            default { & $openPcCheckAct }
        }
    })
    $elBtnPlay.Add_Click({ if ($elBtnPlay.IsEnabled) { $script:launch = $true; $win.Close() } })
    $elTourSkip.Add_Click({ & $closeTour })
    $elTourBack.Add_Click({ if ($script:tourStep -gt 0) { $script:tourStep--; & $updateTour } })
    $elTourNext.Add_Click({
        if ($script:tourStep -lt ($tourSteps.Count - 1)) { $script:tourStep++; & $updateTour }
        else { & $closeTour }
    })

    $win.Add_ContentRendered({
        # Guard warning once per hardware signature
        $sig = '{0}|{1}|{2}' -f $script:guard.Level, $gpu.Name, $Cpu.RamGB
        if ($script:guard.Level -ne 'ok' -and $cfg['guard_seen'] -ne $sig) {
            $iconType = if ($script:guard.Level -eq 'unsupported') { 'Warning' } else { 'Information' }
            [void][System.Windows.Forms.MessageBox]::Show(((T ('guard.level_' + $script:guard.Level)) + "`r`n`r`n" + (Format-GuardText $script:guard) + "`r`n`r`n" + (T 'guard.tip')), 'LnwZaTH', 'OK', $iconType)
            $cfg['guard_seen'] = $sig; try { Save-Ini $cfg } catch { }
        }
        # First-run vendor picker
        if ($cfg['gpu_vendor'] -notin 'nvidia', 'amd', 'common') {
            $pickedVendor = Show-VendorPick $null $cfg $gpu
            $cfg['gpu_vendor'] = if ($pickedVendor -in 'nvidia', 'amd', 'common') { $pickedVendor } else { Get-SettingsVendor $cfg $gpu }
            try { Save-Ini $cfg } catch { }
            & $refreshMain
        }
        # Read-only NVIDIA shader heap check
        if ($gpu.IsNvidia -and $cfg['nv_heap_check'] -ne '0') {
            $exeNow = Find-Exe
            if ($exeNow) {
                try {
                    $heapInfo = Get-NvShaderHeap $exeNow
                    $script:heapLow = [bool]($heapInfo.Known -and $heapInfo.MB -lt (Get-NvHeapWanted $gpu))
                } catch { }
                & $refreshMain
            }
        }
        # Interactive Guided Tour on first run (or when explicitly requested via env)
        if ($env:LNWZATH_OPEN_DOCTOR -eq '1') {
            [void](Show-PcCheck $null ([string]$cfg['game_dir']))
            $win.Close()
            return
        }
        if ($env:LNWZATH_OPEN_ADV -eq '1') {
            & $openAdvAct
            $win.Close()
            return
        }
        if ($env:LNWZATH_TOUR_OPEN -eq '1' -or ($cfg['tour_seen'] -ne '1' -and $env:LNWZATH_NO_TOUR -ne '1')) {
            $script:tourStep = 0
            & $updateTour
        }
    })

    & $refreshMain
    [void]$win.ShowDialog()
    Save-Ini $cfg
    return $script:launch
}
