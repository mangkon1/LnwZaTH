# LnwZaTH WPF Launcher UI (Round 15 - Flat Slab)
# Flat borderless dark shell: single centered canvas, slanted slabs only for the active nav tab,
# the chosen experience mode and the PLAY button. Warm charcoal (#0F081A / #D8190E2B / #1C1030),
# orange accent (#EC4899) with dark ink (#04121A). Built natively in WPF: no WebView, no browser
# process, hardware-accelerated rendering (WindowChrome instead of a layered transparent window),
# no blur or drop-shadow effects, frozen brushes, cached elements. Compatible with PowerShell 5.1 (-STA).

function New-WpfBrush([string]$hex) {
    $conv = New-Object System.Windows.Media.BrushConverter
    $br = $conv.ConvertFromString($hex)
    if ($br -and $br.CanFreeze) { $br.Freeze() }
    return $br
}

function New-WpfSlabBrush([string]$fromHex, [string]$toHex) {
    $conv = New-Object System.Windows.Media.BrushConverter
    $c1 = $conv.ConvertFromString($fromHex)
    $c2 = $conv.ConvertFromString($toHex)
    $g = New-Object System.Windows.Media.LinearGradientBrush
    $g.StartPoint = New-Object System.Windows.Point(0, 0)
    $g.EndPoint = New-Object System.Windows.Point(0, 1)
    [void]$g.GradientStops.Add((New-Object System.Windows.Media.GradientStop($c1.Color, 0)))
    [void]$g.GradientStops.Add((New-Object System.Windows.Media.GradientStop($c2.Color, 1)))
    $g.Freeze()
    return $g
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
    $okBtn.BackColor = $Theme.Accent; $okBtn.ForeColor = $Theme.AccentFg
    $okBtn.Add_Click({ $dlg.Close() })
    [void]$dlg.ShowDialog()
    $dlg.Dispose()
}

# Round 12b: keep each " · "-separated phrase together so a line never breaks "Frame Gen 2x" mid-phrase.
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
    # Round 14 pre-flight: busy flag + latest progress line shown in the action bar.
    $script:prepBusy = $false
    $script:prepStatus = $null
    # Round 15 language packs: busy flag, latest status line, error flag.
    $script:lpBusy = $false
    $script:lpStatus = $null
    $script:lpErr = $false
    $script:subOptBtns = [ordered]@{}
    $script:expSummary = @{}
    $script:expGroups = @()
    $script:expCards = @{}
    $script:expCardSig = ''
    $script:tourStep = 0
    $dot = [string][char]0x00B7

    $xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        xmlns:sh="clr-namespace:System.Windows.Shell;assembly=PresentationFramework"
        Title="LnwZaTH" Width="1060" Height="680" MinWidth="900" MinHeight="600"
        WindowStartupLocation="CenterScreen" WindowStyle="None"
        AllowsTransparency="False" ResizeMode="CanResize" Background="#0F081A"
        Foreground="#FFF7ED" FontSize="13"
        TextOptions.TextFormattingMode="Display" TextOptions.TextRenderingMode="ClearType"
        UseLayoutRounding="True" SnapsToDevicePixels="True">
    <sh:WindowChrome.WindowChrome>
        <sh:WindowChrome CaptionHeight="0" ResizeBorderThickness="6" CornerRadius="0" GlassFrameThickness="0" UseAeroCaptionButtons="False"/>
    </sh:WindowChrome.WindowChrome>
    <Window.Resources>
        <!-- Flat window buttons in the thin title strip -->
        <Style x:Key="WinBtn" TargetType="Button">
            <Setter Property="Background" Value="Transparent"/>
            <Setter Property="Foreground" Value="#C4B5D6"/>
            <Setter Property="BorderThickness" Value="0"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Width" Value="46"/>
            <Setter Property="Height" Value="30"/>
            <Setter Property="FontSize" Value="11"/>
            <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#1C1030"/>
                                <Setter Property="Foreground" Value="#FFF7ED"/>
                            </Trigger>
                            <Trigger Property="IsPressed" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#2A1848"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
        <Style x:Key="WinCloseBtn" TargetType="Button">
            <Setter Property="Background" Value="Transparent"/>
            <Setter Property="Foreground" Value="#C4B5D6"/>
            <Setter Property="BorderThickness" Value="0"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Width" Value="46"/>
            <Setter Property="Height" Value="30"/>
            <Setter Property="FontSize" Value="11"/>
            <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#C42B1C"/>
                                <Setter Property="Foreground" Value="#FFFFFF"/>
                            </Trigger>
                            <Trigger Property="IsPressed" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#9E2216"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <!-- Slanted slab nav tab (idle) -->
        <Style x:Key="NavSlab" TargetType="Button">
            <Setter Property="Background" Value="Transparent"/>
            <Setter Property="Foreground" Value="#C4B5D6"/>
            <Setter Property="BorderThickness" Value="0"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Height" Value="38"/>
            <Setter Property="Padding" Value="18,0"/>
            <Setter Property="Margin" Value="0,0,5,0"/>
            <Setter Property="FontSize" Value="16"/>
            <Setter Property="FontWeight" Value="Bold"/>
            <Setter Property="FontStyle" Value="Italic"/>
            <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Grid>
                            <Border x:Name="slab" Background="{TemplateBinding Background}" CornerRadius="6" RenderTransformOrigin="0.5,0.5">
                                <Border.RenderTransform><SkewTransform AngleX="-12"/></Border.RenderTransform>
                            </Border>
                            <ContentPresenter x:Name="cp" HorizontalAlignment="Center" VerticalAlignment="Center" RenderTransformOrigin="0.5,0.5">
                                <ContentPresenter.RenderTransform><SkewTransform AngleX="12"/></ContentPresenter.RenderTransform>
                            </ContentPresenter>
                        </Grid>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="slab" Property="Background" Value="#1C1030"/>
                                <Setter Property="Foreground" Value="#FFF7ED"/>
                            </Trigger>
                            <Trigger Property="IsPressed" Value="True">
                                <Setter TargetName="slab" Property="Background" Value="#D8190E2B"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
        <!-- Slanted slab nav tab (active: orange gradient with dark ink) -->
        <Style x:Key="NavSlabOn" TargetType="Button">
            <Setter Property="Background" Value="Transparent"/>
            <Setter Property="Foreground" Value="#04121A"/>
            <Setter Property="BorderThickness" Value="0"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Height" Value="38"/>
            <Setter Property="Padding" Value="18,0"/>
            <Setter Property="Margin" Value="0,0,5,0"/>
            <Setter Property="FontSize" Value="16"/>
            <Setter Property="FontWeight" Value="Bold"/>
            <Setter Property="FontStyle" Value="Italic"/>
            <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Grid>
                            <Border x:Name="slab" CornerRadius="6" RenderTransformOrigin="0.5,0.5">
                                <Border.Background>
                                    <LinearGradientBrush StartPoint="0,0" EndPoint="0,1">
                                        <GradientStop Color="#EC4899" Offset="0"/>
                                        <GradientStop Color="#F97316" Offset="0.55"/>
                                        <GradientStop Color="#F59E0B" Offset="1"/>
                                    </LinearGradientBrush>
                                </Border.Background>
                                <Border.RenderTransform><SkewTransform AngleX="-12"/></Border.RenderTransform>
                            </Border>
                            <Border x:Name="hi" Background="#FFFFFF" Opacity="0.14" CornerRadius="6" Visibility="Collapsed" RenderTransformOrigin="0.5,0.5">
                                <Border.RenderTransform><SkewTransform AngleX="-12"/></Border.RenderTransform>
                            </Border>
                            <ContentPresenter x:Name="cp" HorizontalAlignment="Center" VerticalAlignment="Center" RenderTransformOrigin="0.5,0.5">
                                <ContentPresenter.RenderTransform><SkewTransform AngleX="12"/></ContentPresenter.RenderTransform>
                            </ContentPresenter>
                        </Grid>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="hi" Property="Visibility" Value="Visible"/>
                            </Trigger>
                            <Trigger Property="IsPressed" Value="True">
                                <Setter TargetName="hi" Property="Visibility" Value="Visible"/>
                                <Setter TargetName="hi" Property="Opacity" Value="0.05"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <!-- Small flat surface button (actions in action bar, health fix, row actions) -->
        <Style x:Key="SmallBtn" TargetType="Button">
            <Setter Property="Background" Value="#1C1030"/>
            <Setter Property="Foreground" Value="#FFF7ED"/>
            <Setter Property="BorderThickness" Value="0"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Height" Value="38"/>
            <Setter Property="Padding" Value="14,0"/>
            <Setter Property="FontSize" Value="13.5"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}" CornerRadius="7" Padding="{TemplateBinding Padding}">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#2A1848"/>
                                <Setter Property="Foreground" Value="#FFFFFF"/>
                            </Trigger>
                            <Trigger Property="IsPressed" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#D8190E2B"/>
                            </Trigger>
                            <Trigger Property="IsEnabled" Value="False">
                                <Setter TargetName="bd" Property="Background" Value="#D8190E2B"/>
                                <Setter Property="Foreground" Value="#64748B"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <!-- Language option chip (menu TH/EN, subtitle language + level pickers) -->
        <Style x:Key="OptBtn" TargetType="Button">
            <Setter Property="Background" Value="#1C1030"/>
            <Setter Property="Foreground" Value="#FFF7ED"/>
            <Setter Property="BorderThickness" Value="0"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Height" Value="30"/>
            <Setter Property="Padding" Value="12,0"/>
            <Setter Property="FontSize" Value="13"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}" CornerRadius="6" Padding="{TemplateBinding Padding}">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Opacity" Value="0.82"/>
                            </Trigger>
                            <Trigger Property="IsPressed" Value="True">
                                <Setter TargetName="bd" Property="Opacity" Value="0.65"/>
                            </Trigger>
                            <Trigger Property="IsEnabled" Value="False">
                                <Setter TargetName="bd" Property="Opacity" Value="0.4"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <!-- Ghost icon button (tour, gear) -->
        <Style x:Key="GhostBtn" TargetType="Button">
            <Setter Property="Background" Value="Transparent"/>
            <Setter Property="Foreground" Value="#C4B5D6"/>
            <Setter Property="BorderThickness" Value="0"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Width" Value="34"/>
            <Setter Property="Height" Value="32"/>
            <Setter Property="FontSize" Value="14"/>
            <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}" CornerRadius="7">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#1C1030"/>
                                <Setter Property="Foreground" Value="#FFF7ED"/>
                            </Trigger>
                            <Trigger Property="IsPressed" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#2A1848"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <!-- Underlined text link (Change folder, PC check links, tour skip) -->
        <Style x:Key="LinkTextBtn" TargetType="Button">
            <Setter Property="Background" Value="Transparent"/>
            <Setter Property="Foreground" Value="#FFF7ED"/>
            <Setter Property="BorderThickness" Value="0"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Padding" Value="2,2,2,2"/>
            <Setter Property="FontSize" Value="14"/>
            <Setter Property="FontWeight" Value="Bold"/>
            <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border Background="{TemplateBinding Background}" Padding="{TemplateBinding Padding}">
                            <TextBlock x:Name="tx" Text="{TemplateBinding Content}" Foreground="{TemplateBinding Foreground}"
                                       FontSize="{TemplateBinding FontSize}" FontWeight="{TemplateBinding FontWeight}"
                                       TextDecorations="Underline"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter Property="Foreground" Value="#FBBF24"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <!-- Wide PLAY slab (primary call to action) -->
        <Style x:Key="PlayBtn" TargetType="Button">
            <Setter Property="Background" Value="Transparent"/>
            <Setter Property="Foreground" Value="#04121A"/>
            <Setter Property="BorderThickness" Value="0"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Height" Value="52"/>
            <Setter Property="MinWidth" Value="196"/>
            <Setter Property="Padding" Value="0"/>
            <Setter Property="FontWeight" Value="Bold"/>
            <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Grid>
                            <Border x:Name="slab" CornerRadius="7" RenderTransformOrigin="0.5,0.5">
                                <Border.Background>
                                    <LinearGradientBrush StartPoint="0,0" EndPoint="0,1">
                                        <GradientStop Color="#EC4899" Offset="0"/>
                                        <GradientStop Color="#F97316" Offset="0.55"/>
                                        <GradientStop Color="#F59E0B" Offset="1"/>
                                    </LinearGradientBrush>
                                </Border.Background>
                                <Border.RenderTransform><SkewTransform AngleX="-12"/></Border.RenderTransform>
                            </Border>
                            <Border x:Name="hi" Background="#FFFFFF" Opacity="0.15" CornerRadius="7" Visibility="Collapsed" RenderTransformOrigin="0.5,0.5">
                                <Border.RenderTransform><SkewTransform AngleX="-12"/></Border.RenderTransform>
                            </Border>
                            <ContentPresenter x:Name="cp" HorizontalAlignment="Center" VerticalAlignment="Center" RenderTransformOrigin="0.5,0.5">
                                <ContentPresenter.RenderTransform><SkewTransform AngleX="12"/></ContentPresenter.RenderTransform>
                            </ContentPresenter>
                        </Grid>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="hi" Property="Visibility" Value="Visible"/>
                            </Trigger>
                            <Trigger Property="IsPressed" Value="True">
                                <Setter TargetName="hi" Property="Visibility" Value="Visible"/>
                                <Setter TargetName="hi" Property="Background" Value="#000000"/>
                                <Setter TargetName="hi" Property="Opacity" Value="0.12"/>
                            </Trigger>
                            <Trigger Property="IsEnabled" Value="False">
                                <Setter TargetName="slab" Property="Background" Value="#1C1030"/>
                                <Setter TargetName="hi" Property="Visibility" Value="Collapsed"/>
                                <Setter Property="Foreground" Value="#64748B"/>
                                <Setter Property="Cursor" Value="Arrow"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <!-- Narrow chevron slab attached to PLAY (opens the launch menu) -->
        <Style x:Key="MoreBtn" TargetType="Button">
            <Setter Property="Background" Value="Transparent"/>
            <Setter Property="Foreground" Value="#04121A"/>
            <Setter Property="BorderThickness" Value="0"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Width" Value="40"/>
            <Setter Property="Height" Value="52"/>
            <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Grid>
                            <Border x:Name="slab" CornerRadius="7" RenderTransformOrigin="0.5,0.5">
                                <Border.Background>
                                    <LinearGradientBrush StartPoint="0,0" EndPoint="0,1">
                                        <GradientStop Color="#EC4899" Offset="0"/>
                                        <GradientStop Color="#F97316" Offset="0.55"/>
                                        <GradientStop Color="#F59E0B" Offset="1"/>
                                    </LinearGradientBrush>
                                </Border.Background>
                                <Border.RenderTransform><SkewTransform AngleX="-12"/></Border.RenderTransform>
                            </Border>
                            <Border x:Name="hi" Background="#FFFFFF" Opacity="0.15" CornerRadius="7" Visibility="Collapsed" RenderTransformOrigin="0.5,0.5">
                                <Border.RenderTransform><SkewTransform AngleX="-12"/></Border.RenderTransform>
                            </Border>
                            <ContentPresenter x:Name="cp" HorizontalAlignment="Center" VerticalAlignment="Center" RenderTransformOrigin="0.5,0.5">
                                <ContentPresenter.RenderTransform><SkewTransform AngleX="12"/></ContentPresenter.RenderTransform>
                            </ContentPresenter>
                        </Grid>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="hi" Property="Visibility" Value="Visible"/>
                            </Trigger>
                            <Trigger Property="IsPressed" Value="True">
                                <Setter TargetName="hi" Property="Visibility" Value="Visible"/>
                                <Setter TargetName="hi" Property="Background" Value="#000000"/>
                                <Setter TargetName="hi" Property="Opacity" Value="0.12"/>
                            </Trigger>
                            <Trigger Property="IsEnabled" Value="False">
                                <Setter TargetName="slab" Property="Background" Value="#1C1030"/>
                                <Setter TargetName="hi" Property="Visibility" Value="Collapsed"/>
                                <Setter Property="Foreground" Value="#64748B"/>
                                <Setter Property="Cursor" Value="Arrow"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <!-- Dark flat context menu -->
        <Style x:Key="DarkMenu" TargetType="ContextMenu">
            <Setter Property="Background" Value="#D8190E2B"/>
            <Setter Property="Foreground" Value="#FFF7ED"/>
            <Setter Property="BorderBrush" Value="#3D2460"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="Padding" Value="5"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="ContextMenu">
                        <Border Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}"
                                BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="9" Padding="{TemplateBinding Padding}">
                            <StackPanel IsItemsHost="True" KeyboardNavigation.DirectionalNavigation="Cycle"/>
                        </Border>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
        <Style x:Key="DarkMenuItem" TargetType="MenuItem">
            <Setter Property="OverridesDefaultStyle" Value="True"/>
            <Setter Property="Foreground" Value="#FFF7ED"/>
            <Setter Property="FontSize" Value="14"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="MenuItem">
                        <Border x:Name="bd" Background="Transparent" CornerRadius="6" Padding="12,8">
                            <ContentPresenter ContentSource="Header" RecognizesAccessKey="False" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsHighlighted" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#2A1848"/>
                            </Trigger>
                            <Trigger Property="IsEnabled" Value="False">
                                <Setter Property="Foreground" Value="#64748B"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style TargetType="ScrollBar">
            <Setter Property="Background" Value="Transparent"/>
            <Setter Property="Width" Value="8"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="ScrollBar">
                        <Grid Background="Transparent">
                            <Track x:Name="PART_Track" IsDirectionReversed="True">
                                <Track.DecreaseRepeatButton>
                                    <RepeatButton Command="ScrollBar.PageUpCommand" Opacity="0" Focusable="False" IsTabStop="False"/>
                                </Track.DecreaseRepeatButton>
                                <Track.Thumb>
                                    <Thumb MinHeight="24">
                                        <Thumb.Template>
                                            <ControlTemplate TargetType="Thumb">
                                                <Border Background="#3D2460" CornerRadius="4" Margin="1,0"/>
                                            </ControlTemplate>
                                        </Thumb.Template>
                                    </Thumb>
                                </Track.Thumb>
                                <Track.IncreaseRepeatButton>
                                    <RepeatButton Command="ScrollBar.PageDownCommand" Opacity="0" Focusable="False" IsTabStop="False"/>
                                </Track.IncreaseRepeatButton>
                            </Track>
                        </Grid>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style x:Key="SideNav" TargetType="Button">
            <Setter Property="Background" Value="Transparent"/>
            <Setter Property="Foreground" Value="#C4B5D6"/>
            <Setter Property="BorderThickness" Value="0"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Height" Value="74"/>
            <Setter Property="Margin" Value="0,0,0,8"/>
            <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="nb" Background="{TemplateBinding Background}" BorderBrush="Transparent" BorderThickness="1" CornerRadius="12" Padding="4">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="nb" Property="Background" Value="#1C1030"/>
                                <Setter Property="Foreground" Value="#FFF7ED"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
        <Style x:Key="FolderPill" TargetType="Button">
            <Setter Property="Background" Value="#D8190E2B"/>
            <Setter Property="Foreground" Value="#FFF7ED"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Padding" Value="12,5"/>
            <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="fb" Background="{TemplateBinding Background}" BorderBrush="#3D2460" BorderThickness="1" CornerRadius="12" Padding="{TemplateBinding Padding}">
                            <ContentPresenter VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="fb" Property="BorderBrush" Value="#EC4899"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
        <Style x:Key="BudgetBar" TargetType="ProgressBar">
            <Setter Property="Background" Value="#2A1840"/>
            <Setter Property="BorderThickness" Value="0"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="ProgressBar">
                        <Border Background="{TemplateBinding Background}" CornerRadius="5" ClipToBounds="True">
                            <Grid>
                                <Border x:Name="PART_Track"/>
                                <Border x:Name="PART_Indicator" Background="{TemplateBinding Foreground}" CornerRadius="5" HorizontalAlignment="Left"/>
                            </Grid>
                        </Border>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
        <Style x:Key="Switch" TargetType="CheckBox">
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="CheckBox">
                        <Border x:Name="sw" Width="44" Height="24" CornerRadius="12" Background="#3D2460">
                            <Ellipse x:Name="knob" Width="18" Height="18" Fill="#FFF7ED" HorizontalAlignment="Left" Margin="3,0,0,0"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsChecked" Value="True">
                                <Setter TargetName="sw" Property="Background" Value="#EC4899"/>
                                <Setter TargetName="knob" Property="HorizontalAlignment" Value="Right"/>
                                <Setter TargetName="knob" Property="Margin" Value="0,0,3,0"/>
                            </Trigger>
                            <Trigger Property="IsEnabled" Value="False">
                                <Setter TargetName="sw" Property="Opacity" Value="0.5"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
    </Window.Resources>
    <Border x:Name="OuterFrame" Background="#0F081A" BorderBrush="#3D2460" BorderThickness="1">
        <Grid x:Name="RootGrid" ClipToBounds="True">
            <Grid.RowDefinitions>
                <RowDefinition Height="30"/>
                <RowDefinition Height="64"/>
                <RowDefinition Height="*"/>
                <RowDefinition Height="Auto"/>
            </Grid.RowDefinitions>

            <!-- Thin title strip: drag area + flat window buttons -->
            <Grid x:Name="TitleStrip" Grid.Row="0" Background="#0F081A">
                <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Center">
                    <Button x:Name="BtnMin" Style="{StaticResource WinBtn}" Content="&#x2014;"/>
                    <Button x:Name="BtnClose" Style="{StaticResource WinCloseBtn}" Content="&#x2715;"/>
                </StackPanel>
            </Grid>

            <!-- Header: logo | hardware pill | folder pill + tools -->
            <Border Grid.Row="1" Background="#0F081A" BorderBrush="#3D2460" BorderThickness="0,0,0,1">
                <Grid x:Name="HeaderBar" Background="Transparent" Margin="18,0,12,0">
                    <Grid.ColumnDefinitions>
                        <ColumnDefinition Width="Auto"/>
                        <ColumnDefinition Width="*"/>
                        <ColumnDefinition Width="Auto"/>
                    </Grid.ColumnDefinitions>
                    <StackPanel Grid.Column="0" Orientation="Horizontal" VerticalAlignment="Center" Margin="0,0,16,0">
                        <Border x:Name="BrandBadge" Width="36" Height="36" CornerRadius="10" Margin="0,0,10,0">
                            <Border.Background>
                                <LinearGradientBrush StartPoint="0,0" EndPoint="1,1">
                                    <GradientStop Color="#EC4899" Offset="0"/>
                                    <GradientStop Color="#F59E0B" Offset="1"/>
                                </LinearGradientBrush>
                            </Border.Background>
                            <Grid>
                                <TextBlock x:Name="BrandLetter" Text="L" FontSize="21" FontWeight="Bold" FontStyle="Italic" Foreground="#04121A" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                                <Image x:Name="BrandIcon" Width="26" Height="26" Visibility="Collapsed" RenderOptions.BitmapScalingMode="HighQuality"/>
                            </Grid>
                        </Border>
                        <TextBlock Text="LnwZaTH" FontSize="24" FontWeight="Bold" Foreground="#FFF7ED" VerticalAlignment="Center"/>
                    </StackPanel>
                    <Border x:Name="HeroCard" Grid.Column="1" HorizontalAlignment="Center" VerticalAlignment="Center" Background="#F0190E2B" BorderBrush="#3D2460" BorderThickness="1" CornerRadius="18" Padding="14,6" MaxWidth="560">
                        <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
                            <TextBlock Text="&#xE950;" FontFamily="Segoe MDL2 Assets" FontSize="15" Foreground="#EC4899" VerticalAlignment="Center" Margin="0,0,10,0"/>
                            <StackPanel VerticalAlignment="Center">
                                <TextBlock x:Name="TxtGpuName" Text="GPU" FontSize="13.5" FontWeight="SemiBold" Foreground="#FFF7ED" TextTrimming="CharacterEllipsis" MaxWidth="440"/>
                                <TextBlock x:Name="TxtPcSpec" Text="CPU  ·  RAM" FontSize="11.5" Foreground="#C4B5D6" TextTrimming="CharacterEllipsis" MaxWidth="440"/>
                            </StackPanel>
                            <Ellipse x:Name="HealthDot" Width="9" Height="9" Fill="#10B981" VerticalAlignment="Center" Margin="12,0,6,0"/>
                            <TextBlock x:Name="TxtReadyPill" Text="พร้อมใช้งาน" FontSize="12" FontWeight="SemiBold" Foreground="#10B981" VerticalAlignment="Center"/>
                        </StackPanel>
                    </Border>
                    <StackPanel Grid.Column="2" Orientation="Horizontal" VerticalAlignment="Center">
                        <Button x:Name="BtnChangeFolder" Style="{StaticResource FolderPill}" Margin="0,0,8,0" ToolTip="เลือกโฟลเดอร์เกม">
                            <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
                                <TextBlock Text="&#xE8B7;" FontFamily="Segoe MDL2 Assets" FontSize="18" Foreground="#EC4899" VerticalAlignment="Center" Margin="0,0,10,0"/>
                                <StackPanel VerticalAlignment="Center">
                                    <TextBlock x:Name="TxtFolderLabel" Text="โฟลเดอร์เกม" FontSize="12.5" FontWeight="SemiBold" Foreground="#FFF7ED"/>
                                    <TextBlock x:Name="TxtFolderPath" Text="" FontSize="11" Foreground="#C4B5D6" TextTrimming="CharacterEllipsis" MaxWidth="190"/>
                                </StackPanel>
                                <TextBlock Text="&#xE70D;" FontFamily="Segoe MDL2 Assets" FontSize="10" Foreground="#C4B5D6" VerticalAlignment="Center" Margin="10,0,0,0"/>
                            </StackPanel>
                        </Button>
                        <Button x:Name="BtnLang" Style="{StaticResource SmallBtn}" Content="TH / EN" Height="32" Padding="12,0" FontSize="12.5" Margin="0,0,4,0"/>
                        <Button x:Name="BtnTour" Style="{StaticResource GhostBtn}" Content="?" FontWeight="Bold" FontSize="15" Margin="0,0,1,0"/>
                        <Button x:Name="BtnGear" Style="{StaticResource GhostBtn}" Content="&#x2699;" FontSize="15"/>
                    </StackPanel>
                </Grid>
            </Border>

            <!-- Body: slim sidebar + tab pages -->
            <Grid Grid.Row="2">
                <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="118"/>
                    <ColumnDefinition Width="*"/>
                </Grid.ColumnDefinitions>
                <Border Grid.Column="0" Background="#0F081A" BorderBrush="#3D2460" BorderThickness="0,0,1,0">
                    <DockPanel Margin="8,12,8,8">
                        <StackPanel DockPanel.Dock="Bottom">
                            <Button x:Name="BtnNavPc" Style="{StaticResource SideNav}" Height="40">
                                <StackPanel Orientation="Horizontal" HorizontalAlignment="Center">
                                    <TextBlock Text="&#xE9D9;" FontFamily="Segoe MDL2 Assets" FontSize="14" VerticalAlignment="Center" Margin="0,0,6,0"/>
                                    <TextBlock x:Name="TxtNavPc" Text="ตรวจเครื่อง" FontSize="12" VerticalAlignment="Center"/>
                                </StackPanel>
                            </Button>
                        </StackPanel>
                        <StackPanel>
                            <Button x:Name="BtnNavPlay" Style="{StaticResource SideNav}" Tag="home">
                                <StackPanel HorizontalAlignment="Center">
                                    <TextBlock Text="&#xE80F;" FontFamily="Segoe MDL2 Assets" FontSize="22" HorizontalAlignment="Center"/>
                                    <TextBlock x:Name="TxtNavHome" Text="หน้าหลัก" FontSize="12.5" HorizontalAlignment="Center" Margin="0,4,0,0"/>
                                </StackPanel>
                            </Button>
                            <Button x:Name="BtnNavBudget" Style="{StaticResource SideNav}" Tag="budget">
                                <StackPanel HorizontalAlignment="Center">
                                    <TextBlock Text="&#xE950;" FontFamily="Segoe MDL2 Assets" FontSize="22" HorizontalAlignment="Center"/>
                                    <TextBlock x:Name="TxtNavBudget" Text="ประสิทธิภาพ" FontSize="12.5" HorizontalAlignment="Center" Margin="0,4,0,0"/>
                                </StackPanel>
                            </Button>
                            <Button x:Name="BtnNavAdv" Style="{StaticResource SideNav}" Tag="adv">
                                <StackPanel HorizontalAlignment="Center">
                                    <TextBlock Text="&#xE713;" FontFamily="Segoe MDL2 Assets" FontSize="22" HorizontalAlignment="Center"/>
                                    <TextBlock x:Name="TxtNavAdv" Text="ตั้งค่าขั้นสูง" FontSize="12.5" HorizontalAlignment="Center" Margin="0,4,0,0"/>
                                </StackPanel>
                            </Button>
                            <Button x:Name="BtnNavSafe" Style="{StaticResource SideNav}" Tag="safe">
                                <StackPanel HorizontalAlignment="Center">
                                    <TextBlock Text="&#xE777;" FontFamily="Segoe MDL2 Assets" FontSize="22" HorizontalAlignment="Center"/>
                                    <TextBlock x:Name="TxtNavSafe" Text="สำรอง / ย้อนกลับ" FontSize="12.5" HorizontalAlignment="Center" TextAlignment="Center" TextWrapping="Wrap" Margin="0,4,0,0"/>
                                </StackPanel>
                            </Button>
                        </StackPanel>
                    </DockPanel>
                </Border>

                <!-- Tab 1: home (poster showcase + female lead picker + one Play button) -->
                <Grid x:Name="PageHome" Grid.Column="1">
                    <Grid Margin="18,10,18,8">
                        <Grid.RowDefinitions>
                            <RowDefinition Height="*"/>
                            <RowDefinition Height="Auto"/>
                            <RowDefinition Height="Auto"/>
                            <RowDefinition Height="Auto"/>
                        </Grid.RowDefinitions>
                        <Viewbox Grid.Row="0" Stretch="Uniform" StretchDirection="Both" HorizontalAlignment="Center" VerticalAlignment="Center" Margin="0,2,0,4">
                            <Border x:Name="HomePosterFrame" Width="640" Height="640" CornerRadius="22" Padding="5" Background="#140B22">
                                <Border.BorderBrush>
                                    <LinearGradientBrush StartPoint="0,0" EndPoint="1,1">
                                        <GradientStop Color="#F43F5E" Offset="0"/>
                                        <GradientStop Color="#EC4899" Offset="0.45"/>
                                        <GradientStop Color="#F97316" Offset="0.75"/>
                                        <GradientStop Color="#FBBF24" Offset="1"/>
                                    </LinearGradientBrush>
                                </Border.BorderBrush>
                                <Border.BorderThickness>4</Border.BorderThickness>
                                <Border.Effect>
                                    <DropShadowEffect Color="#EC4899" BlurRadius="34" ShadowDepth="0" Opacity="0.55"/>
                                </Border.Effect>
                                <Border CornerRadius="14" Background="#140B22" ClipToBounds="True">
                                    <Image x:Name="HomePosterHero" Stretch="Uniform" IsHitTestVisible="False" Visibility="Collapsed" RenderOptions.BitmapScalingMode="HighQuality"/>
                                </Border>
                            </Border>
                        </Viewbox>
                        <Border x:Name="HomeProtagonistPanel" Grid.Row="1" HorizontalAlignment="Center" VerticalAlignment="Center" Margin="0,4,0,2" Background="#F0190E2B" BorderBrush="#3D2460" BorderThickness="1" CornerRadius="10" Padding="12,6">
                            <StackPanel>
                                <StackPanel Orientation="Horizontal" HorizontalAlignment="Center" VerticalAlignment="Center">
                                    <TextBlock x:Name="TxtHomeProtagonistLabel" Text="ตัวเอกหญิง" FontSize="12.5" FontWeight="SemiBold" Foreground="#C4B5D6" VerticalAlignment="Center" Margin="0,0,10,0"/>
                                    <Button x:Name="BtnHomeLucia" Style="{StaticResource OptBtn}" Content="ลูเซีย (Lucia)" MinWidth="116" Height="30" Margin="0,0,6,0" Background="#EC4899" Foreground="#04121A"/>
                                    <Button x:Name="BtnHomeMandy" Style="{StaticResource OptBtn}" Content="แมนดี้ (Mandy)" MinWidth="116" Height="30" Background="#1C1030" Foreground="#FFF7ED"/>
                                </StackPanel>
                                <TextBlock x:Name="TxtHomeProtagonistNote" Text="บันทึกค่าที่เลือกไว้ใน ini (เกมยังไม่รองรับการสลับตัวละครจาก launcher)" FontSize="10.5" Foreground="#8B7AA3" HorizontalAlignment="Center" TextAlignment="Center" TextWrapping="Wrap" Margin="0,4,0,0"/>
                            </StackPanel>
                        </Border>
                        <Button x:Name="BtnHomePlay" Grid.Row="2" Style="{StaticResource PlayBtn}" Height="60" MinWidth="320" HorizontalAlignment="Center" Margin="0,6,0,2">
                            <StackPanel Orientation="Horizontal" VerticalAlignment="Center" Margin="26,0,26,0">
                                <TextBlock Text="&#x25B6;" FontSize="24" FontWeight="Bold" Margin="0,0,14,0" VerticalAlignment="Center"/>
                                <TextBlock x:Name="TxtHomePlayLabel" Text="เล่นเกม / Play" FontSize="26" FontWeight="Bold" VerticalAlignment="Center"/>
                            </StackPanel>
                        </Button>
                        <TextBlock x:Name="TxtHomePlanSummary" Grid.Row="3" Text="" FontSize="12.5" Foreground="#C4B5D6" HorizontalAlignment="Center" TextAlignment="Center" TextWrapping="Wrap" Margin="12,2,12,4"/>
                    </Grid>
                    <!-- Kept for existing lookups and updates; not shown on the poster home. -->
                    <Grid x:Name="HomeLegacyPanel" Visibility="Collapsed">

                        <Image x:Name="HomePosterBg" Stretch="UniformToFill" Opacity="0.38" IsHitTestVisible="False" Visibility="Collapsed" RenderOptions.BitmapScalingMode="HighQuality"/>
                        <Border x:Name="HomePosterScrim" IsHitTestVisible="False" Visibility="Collapsed">
                            <Border.Background>
                                <LinearGradientBrush StartPoint="1,0" EndPoint="0,1">
                                    <GradientStop Color="#66140B22" Offset="0"/>
                                    <GradientStop Color="#B30F081A" Offset="0.55"/>
                                    <GradientStop Color="#E60F081A" Offset="1"/>
                                </LinearGradientBrush>
                            </Border.Background>
                        </Border>
                        <StackPanel Margin="22,14,22,12">
                            <Border x:Name="HomeHeroBanner" Height="136" CornerRadius="14" BorderThickness="1.5" Margin="0,0,0,10" ClipToBounds="True" Background="#1C1030">
                                <Border.BorderBrush>
                                    <LinearGradientBrush StartPoint="0,0" EndPoint="1,0">
                                        <GradientStop Color="#F43F5E" Offset="0"/>
                                        <GradientStop Color="#FBBF24" Offset="1"/>
                                    </LinearGradientBrush>
                                </Border.BorderBrush>
                                <Grid>
                                    <Image Stretch="UniformToFill" HorizontalAlignment="Right" Width="420" IsHitTestVisible="False" Visibility="Collapsed" RenderOptions.BitmapScalingMode="HighQuality"/>
                                    <Border IsHitTestVisible="False">
                                        <Border.Background>
                                            <LinearGradientBrush StartPoint="0,0" EndPoint="1,0">
                                                <GradientStop Color="#FF1C1030" Offset="0"/>
                                                <GradientStop Color="#F21C1030" Offset="0.52"/>
                                                <GradientStop Color="#66140B22" Offset="1"/>
                                            </LinearGradientBrush>
                                        </Border.Background>
                                    </Border>
                                    <StackPanel Margin="18,12,18,10" VerticalAlignment="Center" HorizontalAlignment="Left" MaxWidth="520">
                                        <TextBlock Text="LnwZaTH" FontSize="26" FontWeight="Bold" Foreground="#FBBF24"/>
                                        <TextBlock x:Name="TxtHeroKicker" Text="PLAY" FontSize="11" FontWeight="Bold" Foreground="#EC4899" Margin="0,2,0,0"/>
                                        <TextBlock x:Name="TxtVerdictTitle" Text="Ready when you are." FontSize="20" FontWeight="Bold" Foreground="#FFF7ED" TextWrapping="Wrap"/>
                                        <TextBlock x:Name="TxtHeroSub" Text="" FontSize="12.5" Foreground="#C4B5D6" TextWrapping="Wrap"/>
                                        <TextBlock x:Name="TxtPcKicker" Text="THIS PC" FontSize="10" Foreground="#C4B5D6" Visibility="Collapsed"/>
                                    </StackPanel>
                                </Grid>
                            </Border>
                            <Border x:Name="HealthBanner" Background="#F0190E2B" BorderBrush="#3D2460" BorderThickness="1" CornerRadius="10" Padding="12,7" Margin="0,0,0,12">
                                <Grid>
                                    <Grid.ColumnDefinitions>
                                        <ColumnDefinition Width="*"/>
                                        <ColumnDefinition Width="Auto"/>
                                    </Grid.ColumnDefinitions>
                                    <TextBlock x:Name="TxtHealth" Grid.Column="0" Text="Ready" FontSize="13.5" Foreground="#FFF7ED" VerticalAlignment="Center" TextWrapping="Wrap"/>
                                    <Button x:Name="BtnHealthFix" Grid.Column="1" Style="{StaticResource SmallBtn}" Content="PC check" Height="30" Padding="12,0" FontSize="12.5" VerticalAlignment="Center" Margin="10,0,0,0"/>
                                </Grid>
                            </Border>
                        </StackPanel>
                    </Grid>
                </Grid>


                <!-- Tab 2: hardware budget -->
                <ScrollViewer x:Name="PageBudget" Grid.Column="1" Visibility="Collapsed" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled" HorizontalContentAlignment="Stretch" Focusable="False">
                    <StackPanel Margin="22,16,22,12">
                        <!-- Home budget summary kept for lookups; the budget cards below show the same readings. -->
                        <Grid Visibility="Collapsed">
                                <Border x:Name="HomeBudgetCard" Background="#F0190E2B" BorderBrush="#3D2460" BorderThickness="1" CornerRadius="12" Padding="16,12">
                                    <StackPanel>
                                        <Grid Margin="0,0,0,10">
                                            <StackPanel Orientation="Horizontal">
                                                <TextBlock Text="&#xE7F4;" FontFamily="Segoe MDL2 Assets" FontSize="15" Foreground="#EC4899" VerticalAlignment="Center" Margin="0,0,8,0"/>
                                                <TextBlock x:Name="TxtHomeBudgetTitle" Text="การใช้งานเครื่อง" FontSize="15" FontWeight="Bold" Foreground="#FFF7ED" VerticalAlignment="Center"/>
                                            </StackPanel>
                                            <StackPanel Orientation="Horizontal" HorizontalAlignment="Right">
                                                <TextBlock Text="&#xE946;" FontFamily="Segoe MDL2 Assets" FontSize="12" Foreground="#C4B5D6" VerticalAlignment="Center" Margin="0,0,6,0"/>
                                                <TextBlock x:Name="TxtHomeBudgetHint" Text="อัปเดตสด" FontSize="12" Foreground="#C4B5D6" VerticalAlignment="Center"/>
                                            </StackPanel>
                                        </Grid>
                                        <Grid>
                                            <Grid.ColumnDefinitions>
                                                <ColumnDefinition Width="*"/>
                                                <ColumnDefinition Width="18"/>
                                                <ColumnDefinition Width="*"/>
                                                <ColumnDefinition Width="18"/>
                                                <ColumnDefinition Width="*"/>
                                            </Grid.ColumnDefinitions>
                                            <StackPanel Grid.Column="0">
                                                <TextBlock Text="CPU" FontSize="12.5" FontWeight="SemiBold" Foreground="#FFF7ED" Margin="0,0,0,5"/>
                                                <Grid>
                                                    <ProgressBar x:Name="BarHomeCpu" Style="{StaticResource BudgetBar}" Foreground="#FBBF24" Height="10" Minimum="0" Maximum="100"/>
                                                    <TextBlock x:Name="TxtHomeCpu" Text="-" FontSize="12" Foreground="#FFF7ED" HorizontalAlignment="Right" Margin="0,-20,0,0"/>
                                                </Grid>
                                            </StackPanel>
                                            <StackPanel Grid.Column="2">
                                                <TextBlock Text="RAM" FontSize="12.5" FontWeight="SemiBold" Foreground="#FFF7ED" Margin="0,0,0,5"/>
                                                <Grid>
                                                    <ProgressBar x:Name="BarHomeRam" Style="{StaticResource BudgetBar}" Foreground="#F43F5E" Height="10" Minimum="0" Maximum="100"/>
                                                    <TextBlock x:Name="TxtHomeRam" Text="-" FontSize="12" Foreground="#FFF7ED" HorizontalAlignment="Right" Margin="0,-20,0,0"/>
                                                </Grid>
                                            </StackPanel>
                                            <StackPanel Grid.Column="4">
                                                <TextBlock Text="VRAM" FontSize="12.5" FontWeight="SemiBold" Foreground="#FFF7ED" Margin="0,0,0,5"/>
                                                <Grid>
                                                    <ProgressBar x:Name="BarHomeVram" Style="{StaticResource BudgetBar}" Foreground="#C084FC" Height="10" Minimum="0" Maximum="100"/>
                                                    <TextBlock x:Name="TxtHomeVram" Text="-" FontSize="12" Foreground="#FFF7ED" HorizontalAlignment="Right" Margin="0,-20,0,0"/>
                                                </Grid>
                                            </StackPanel>
                                        </Grid>
                                    </StackPanel>
                                </Border>
                        </Grid>
                        <TextBlock x:Name="TxtBudgetTitle" Text="ประสิทธิภาพ" FontSize="24" FontWeight="Bold" Foreground="#FFF7ED"/>
                        <TextBlock x:Name="TxtBudgetLive" Text="ประมาณการจากการตั้งค่าปัจจุบัน — คิดจากสเปคเครื่องนี้ (ไม่ใช่ค่าที่ใช้อยู่จริง)" FontSize="12.5" Foreground="#C4B5D6" Margin="0,3,0,10" TextWrapping="Wrap"/>
                        <!-- PRIMARY: estimate for the current settings (what-if, recalculates on every change) -->
                        <Border x:Name="BudgetPlanCard" Background="#F0190E2B" BorderBrush="#3D2460" BorderThickness="1" CornerRadius="12" Padding="16,12">
                            <StackPanel>
                                <Grid>
                                    <StackPanel Orientation="Horizontal">
                                        <TextBlock Text="&#xE9D9;" FontFamily="Segoe MDL2 Assets" FontSize="16" Foreground="#FBBF24" VerticalAlignment="Center" Margin="0,0,8,0"/>
                                        <TextBlock x:Name="TxtPlanTitle" Text="ประมาณการจากการตั้งค่าปัจจุบัน" FontSize="16" FontWeight="Bold" Foreground="#FFF7ED"/>
                                    </StackPanel>
                                    <TextBlock x:Name="TxtPlanStatus" Text="" FontSize="13.5" FontWeight="SemiBold" Foreground="#10B981" HorizontalAlignment="Right" VerticalAlignment="Center" TextWrapping="Wrap"/>
                                </Grid>
                                <UniformGrid Columns="3" Margin="0,10,0,0">
                                    <Border Background="#A00F081A" BorderBrush="#3D2460" BorderThickness="1" CornerRadius="10" Padding="12,10" Margin="0,0,10,0">
                                        <StackPanel>
                                            <TextBlock Text="VRAM (ประมาณการ)" FontSize="12.5" FontWeight="SemiBold" Foreground="#C4B5D6"/>
                                            <StackPanel Orientation="Horizontal" Margin="0,2,0,0">
                                                <TextBlock x:Name="TxtPlanVramBig" Text="-" FontSize="24" FontWeight="Bold" Foreground="#FFF7ED"/>
                                                <TextBlock x:Name="TxtPlanVramPct" Text="" FontSize="13" FontWeight="SemiBold" Foreground="#C4B5D6" VerticalAlignment="Bottom" Margin="8,0,0,4"/>
                                            </StackPanel>
                                            <TextBlock x:Name="TxtPlanVram" Text="คาดว่าจะใช้ - / เพดาน - / เหลือ - (± -)" FontSize="11.5" Foreground="#C4B5D6" TextWrapping="Wrap" Margin="0,2,0,6"/>
                                            <ProgressBar x:Name="BarPlanVram" Style="{StaticResource BudgetBar}" Foreground="#C084FC" Height="8" Minimum="0" Maximum="100"/>
                                        </StackPanel>
                                    </Border>
                                    <Border Background="#A00F081A" BorderBrush="#3D2460" BorderThickness="1" CornerRadius="10" Padding="12,10" Margin="0,0,10,0">
                                        <StackPanel>
                                            <TextBlock Text="RAM (ประมาณการ)" FontSize="12.5" FontWeight="SemiBold" Foreground="#C4B5D6"/>
                                            <StackPanel Orientation="Horizontal" Margin="0,2,0,0">
                                                <TextBlock x:Name="TxtPlanRamBig" Text="-" FontSize="24" FontWeight="Bold" Foreground="#FFF7ED"/>
                                                <TextBlock x:Name="TxtPlanRamPct" Text="" FontSize="13" FontWeight="SemiBold" Foreground="#C4B5D6" VerticalAlignment="Bottom" Margin="8,0,0,4"/>
                                            </StackPanel>
                                            <TextBlock x:Name="TxtPlanRam" Text="คาดว่าจะใช้ - / เพดาน - / เหลือ - (± -)" FontSize="11.5" Foreground="#C4B5D6" TextWrapping="Wrap" Margin="0,2,0,6"/>
                                            <ProgressBar x:Name="BarPlanRam" Style="{StaticResource BudgetBar}" Foreground="#F43F5E" Height="8" Minimum="0" Maximum="100"/>
                                        </StackPanel>
                                    </Border>
                                    <Border Background="#A00F081A" BorderBrush="#3D2460" BorderThickness="1" CornerRadius="10" Padding="12,10">
                                        <StackPanel>
                                            <TextBlock Text="CPU (ประมาณการ)" FontSize="12.5" FontWeight="SemiBold" Foreground="#C4B5D6"/>
                                            <StackPanel Orientation="Horizontal" Margin="0,2,0,0">
                                                <TextBlock x:Name="TxtPlanCpuBig" Text="-" FontSize="24" FontWeight="Bold" Foreground="#FFF7ED"/>
                                                <TextBlock x:Name="TxtPlanCpuPct" Text="" FontSize="13" FontWeight="SemiBold" Foreground="#C4B5D6" VerticalAlignment="Bottom" Margin="8,0,0,4"/>
                                            </StackPanel>
                                            <TextBlock x:Name="TxtPlanCpu" Text="คาดว่าจะใช้ - / เพดาน - / เหลือ - (± -)" FontSize="11.5" Foreground="#C4B5D6" TextWrapping="Wrap" Margin="0,2,0,6"/>
                                            <ProgressBar x:Name="BarPlanCpu" Style="{StaticResource BudgetBar}" Foreground="#FBBF24" Height="8" Minimum="0" Maximum="100"/>
                                        </StackPanel>
                                    </Border>
                                </UniformGrid>
                                <TextBlock x:Name="TxtPlanAdvice" Text="" FontSize="12.5" Foreground="#C4B5D6" Margin="0,10,0,0" TextWrapping="Wrap"/>
                                <TextBlock x:Name="TxtPlanProfile" Text="" FontSize="12" Foreground="#FFF7ED" Margin="0,8,0,0" TextWrapping="Wrap"/>
                                <TextBlock x:Name="TxtPlanDeltas" Text="" FontSize="12" Foreground="#C4B5D6" Margin="0,4,0,0" TextWrapping="Wrap"/>
                                <TextBlock x:Name="TxtPlanMinReq" Text="" FontSize="11.5" Foreground="#C4B5D6" Margin="0,4,0,0" TextWrapping="Wrap"/>
                                <!-- What-if preview: does not change saved settings until you apply them on the cards / Pro Mode -->
                                <StackPanel Orientation="Horizontal" Margin="0,10,0,0">
                                    <TextBlock Text="What-if (ดูผลก่อน ไม่บันทึก):" FontSize="12" Foreground="#FBBF24" VerticalAlignment="Center" Margin="0,0,8,0"/>
                                    <ComboBox x:Name="WhatIfResolution" Foreground="#1A1026" Background="#F3F0F7" Width="126" Height="28" FontSize="11.5" BorderBrush="#3D2460" VerticalAlignment="Center" ToolTip="ความละเอียด output (what-if)"/>
                                    <ComboBox x:Name="WhatIfScale" Foreground="#1A1026" Background="#F3F0F7" Width="112" Height="28" FontSize="11.5" BorderBrush="#3D2460" Margin="6,0,0,0" VerticalAlignment="Center" ToolTip="resolution scale % (what-if)"/>
                                    <ComboBox x:Name="WhatIfFps" Foreground="#1A1026" Background="#F3F0F7" Width="96" Height="28" FontSize="11.5" BorderBrush="#3D2460" Margin="6,0,0,0" VerticalAlignment="Center" ToolTip="fps cap (what-if)"/>
                                    <ComboBox x:Name="WhatIfAssist" Foreground="#1A1026" Background="#F3F0F7" Width="136" Height="28" FontSize="11.5" BorderBrush="#3D2460" Margin="6,0,0,0" VerticalAlignment="Center" ToolTip="cpu_assist (what-if)"/>
                                    <Button x:Name="BtnWhatIfClear" Style="{StaticResource SmallBtn}" Height="28" Padding="10,0" Margin="6,0,0,0" FontSize="11.5" Content="ล้าง What-if"/>
                                </StackPanel>
                                <TextBlock x:Name="TxtPlanWhatIfNote" Text="" FontSize="11.5" Foreground="#FBBF24" Margin="0,4,0,0" TextWrapping="Wrap"/>
                                <StackPanel Orientation="Horizontal" Margin="0,10,0,0">
                                    <Button x:Name="BtnBudgetReset" Style="{StaticResource SmallBtn}" Height="34" Padding="14,0" Content="Reset ค่าประสิทธิภาพ"/>
                                    <Button x:Name="BtnCalibrate" Style="{StaticResource SmallBtn}" Height="34" Padding="14,0" Margin="8,0,0,0" Content="Calibrate จากผล benchmark"/>
                                </StackPanel>
                            </StackPanel>
                        </Border>
                        <!-- Preset cards = the controls that drive the estimate above -->
                        <StackPanel x:Name="ExpSection" Margin="0,14,0,10">
                            <TextBlock x:Name="TxtExpTitle" Text="Experience mode" FontSize="16" FontWeight="Bold" Foreground="#FFF7ED" Margin="4,0,0,9" Visibility="Collapsed"/>
                            <UniformGrid x:Name="ExpGrid" Rows="1" Columns="3"/>
                            <TextBlock x:Name="TxtExpLine1" Text="" FontSize="13.5" FontWeight="SemiBold" Foreground="#FFF7ED" Margin="4,10,0,0" TextWrapping="Wrap"/>
                            <TextBlock x:Name="TxtExpLine2" Text="" FontSize="12.5" Foreground="#C4B5D6" Margin="4,3,0,0" TextWrapping="Wrap"/>
                            <TextBlock x:Name="TxtExpNote" Text="" FontSize="12.5" Foreground="#EC4899" Margin="4,6,0,0" TextWrapping="Wrap"/>
                            <TextBlock x:Name="TxtPrewarm" Text="" FontSize="12" Foreground="#C4B5D6" Margin="4,4,0,0" TextWrapping="Wrap"/>
                        </StackPanel>
                        <!-- SECONDARY: live machine status (actual readings right now) -->
                        <StackPanel Orientation="Horizontal" Margin="0,6,0,6">
                            <Ellipse Width="8" Height="8" Fill="#10B981" VerticalAlignment="Center" Margin="0,0,8,0"/>
                            <TextBlock x:Name="TxtLiveTitle" Text="สถานะเครื่องตอนนี้ (ของจริง) — ไม่ใช่ประมาณการ" FontSize="13" FontWeight="SemiBold" Foreground="#C4B5D6"/>
                        </StackPanel>
                        <UniformGrid Columns="3">
                            <Border Background="#B0100B1E" BorderBrush="#2E1D49" BorderThickness="1" CornerRadius="10" Padding="12,8" Margin="0,0,10,0" MinHeight="78">
                                <StackPanel>
                                    <StackPanel Orientation="Horizontal">
                                        <TextBlock Text="CPU ตอนนี้" FontSize="12" FontWeight="SemiBold" Foreground="#C4B5D6" VerticalAlignment="Center"/>
                                        <TextBlock x:Name="TxtBudCpu" Text="-" FontSize="19" FontWeight="Bold" Foreground="#FFF7ED" HorizontalAlignment="Right" Margin="8,0,0,0"/>
                                    </StackPanel>
                                    <TextBlock x:Name="TxtBudCpuSub" Text="" FontSize="11" Foreground="#C4B5D6" TextWrapping="Wrap" Margin="0,1,0,4"/>
                                    <ProgressBar x:Name="BarBudCpu" Style="{StaticResource BudgetBar}" Foreground="#FBBF24" Height="6" Minimum="0" Maximum="100"/>
                                    <Grid Margin="0,6,0,0">
                                        <TextBlock x:Name="TxtBudAssist" Text="ช่วย CPU (cpu_assist)" FontSize="11.5" FontWeight="SemiBold" Foreground="#FFF7ED" VerticalAlignment="Center"/>
                                        <CheckBox x:Name="TogCpuAssist" Style="{StaticResource Switch}" HorizontalAlignment="Right" VerticalAlignment="Center"/>
                                    </Grid>
                                </StackPanel>
                            </Border>
                            <Border Background="#B0100B1E" BorderBrush="#2E1D49" BorderThickness="1" CornerRadius="10" Padding="12,8" Margin="0,0,10,0" MinHeight="78">
                                <StackPanel>
                                    <TextBlock Text="RAM ตอนนี้" FontSize="12" FontWeight="SemiBold" Foreground="#C4B5D6"/>
                                    <TextBlock x:Name="TxtBudRam" Text="-" FontSize="19" FontWeight="Bold" Foreground="#FFF7ED" Margin="0,2,0,0"/>
                                    <TextBlock x:Name="TxtBudRamSub" Text="" FontSize="11" Foreground="#C4B5D6" TextWrapping="Wrap" Margin="0,1,0,4"/>
                                    <ProgressBar x:Name="BarBudRam" Style="{StaticResource BudgetBar}" Foreground="#F43F5E" Height="6" Minimum="0" Maximum="100"/>
                                </StackPanel>
                            </Border>
                            <Border Background="#B0100B1E" BorderBrush="#2E1D49" BorderThickness="1" CornerRadius="10" Padding="12,8" MinHeight="78">
                                <StackPanel>
                                    <TextBlock Text="VRAM ตอนนี้" FontSize="12" FontWeight="SemiBold" Foreground="#C4B5D6"/>
                                    <TextBlock x:Name="TxtBudVram" Text="-" FontSize="19" FontWeight="Bold" Foreground="#FFF7ED" Margin="0,2,0,0"/>
                                    <TextBlock x:Name="TxtBudVramSub" Text="" FontSize="11" Foreground="#C4B5D6" TextWrapping="Wrap" Margin="0,1,0,4"/>
                                    <ProgressBar x:Name="BarBudVram" Style="{StaticResource BudgetBar}" Foreground="#C084FC" Height="6" Minimum="0" Maximum="100"/>
                                </StackPanel>
                            </Border>
                        </UniformGrid>
                        <TextBlock x:Name="TxtBudgetNote" Text="" FontSize="11" Foreground="#8E7FA8" Margin="2,8,0,0" TextWrapping="Wrap"/>
                    </StackPanel>
                </ScrollViewer>

                <!-- Tab 3: advanced / pro mode -->
                <ScrollViewer x:Name="PageAdv" Grid.Column="1" Visibility="Collapsed" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled" HorizontalContentAlignment="Stretch" Focusable="False">
                    <StackPanel Margin="22,16,22,12">
                        <TextBlock x:Name="TxtAdvTitle" Text="ตั้งค่าขั้นสูง (Pro Mode)" FontSize="24" FontWeight="Bold" Foreground="#FFF7ED"/>
                        <TextBlock x:Name="TxtAdvSub" Text="ปรับค่าเองได้ละเอียดขึ้น" FontSize="13" Foreground="#C4B5D6" Margin="0,2,0,12"/>
                        <UniformGrid x:Name="PerfPanel" Columns="2"/>
                        <!-- P1: frame pacing warning + read-only checklists + reset -->
                        <Border Background="#F0190E2B" BorderBrush="#3D2460" BorderThickness="1" CornerRadius="12" Padding="14,10" Margin="0,0,10,10">
                            <StackPanel>
                                <TextBlock x:Name="TxtPacingNote" Text="" FontSize="12.5" Foreground="#FBBF24" TextWrapping="Wrap"/>
                                <TextBlock x:Name="TxtPerfChecklist" Text="" FontSize="12" Foreground="#C4B5D6" TextWrapping="Wrap" Margin="0,6,0,0"/>
                                <StackPanel Orientation="Horizontal" Margin="0,10,0,0">
                                    <Button x:Name="BtnPerfReset" Style="{StaticResource SmallBtn}" Height="34" Padding="14,0" Content="Reset ค่า [perf] ทั้งหมด"/>
                                    <Button x:Name="BtnRecheck" Style="{StaticResource SmallBtn}" Height="34" Padding="14,0" Margin="8,0,0,0" Content="ตรวจ HAGS / ReBAR / NVIDIA อีกครั้ง"/>
                                </StackPanel>
                            </StackPanel>
                        </Border>
                        <Grid Margin="0,6,0,12">
                            <Button x:Name="BtnOpenAdv" Style="{StaticResource SmallBtn}" Height="36" Padding="16,0" HorizontalAlignment="Left">
                                <StackPanel Orientation="Horizontal">
                                    <TextBlock Text="&#xE713;" FontFamily="Segoe MDL2 Assets" FontSize="14" VerticalAlignment="Center" Margin="0,0,8,0"/>
                                    <TextBlock x:Name="TxtOpenAdv" Text="เปิดหน้าตั้งค่าเกมและภาพทั้งหมด" FontSize="13" FontWeight="SemiBold" VerticalAlignment="Center"/>
                                </StackPanel>
                            </Button>
                        </Grid>
                    <!-- Language packs: menu language + subtitle language/level, loaded from the pack repository -->
                    <Border x:Name="LangSection" Background="#F0190E2B" CornerRadius="8" Padding="14,10" Margin="0,0,0,12">
                        <StackPanel>
                            <Grid>
                                <Grid.ColumnDefinitions>
                                    <ColumnDefinition Width="Auto"/>
                                    <ColumnDefinition Width="*"/>
                                    <ColumnDefinition Width="Auto"/>
                                </Grid.ColumnDefinitions>
                                <TextBlock x:Name="TxtLangTitle" Grid.Column="0" Text="Language" FontSize="16" FontWeight="Bold" Foreground="#FFF7ED" VerticalAlignment="Center"/>
                                <TextBlock x:Name="TxtLangStatus" Grid.Column="1" Text="" FontSize="13" Foreground="#C4B5D6" VerticalAlignment="Center" TextTrimming="CharacterEllipsis" Margin="12,0,10,0"/>
                                <Button x:Name="BtnLangLoad" Grid.Column="2" Style="{StaticResource SmallBtn}" Content="Load language" Height="32" Padding="14,0" FontSize="13" VerticalAlignment="Center"/>
                            </Grid>
                            <Grid Margin="0,9,0,0">
                                <Grid.ColumnDefinitions>
                                    <ColumnDefinition Width="104"/>
                                    <ColumnDefinition Width="*"/>
                                </Grid.ColumnDefinitions>
                                <Grid.RowDefinitions>
                                    <RowDefinition Height="Auto"/>
                                    <RowDefinition Height="Auto"/>
                                </Grid.RowDefinitions>
                                <TextBlock x:Name="TxtMenuLang" Grid.Row="0" Grid.Column="0" Text="Menu" FontSize="13" Foreground="#C4B5D6" VerticalAlignment="Center"/>
                                <StackPanel Grid.Row="0" Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center">
                                    <Button x:Name="BtnMenuTh" Style="{StaticResource OptBtn}" Content="TH" Margin="0,0,6,0"/>
                                    <Button x:Name="BtnMenuEn" Style="{StaticResource OptBtn}" Content="EN" Margin="0,0,6,0"/>
                                </StackPanel>
                                <TextBlock x:Name="TxtSubLang" Grid.Row="1" Grid.Column="0" Text="Subtitles" FontSize="13" Foreground="#C4B5D6" VerticalAlignment="Center" Margin="0,8,0,0"/>
                                <WrapPanel x:Name="SubOptsPanel" Grid.Row="1" Grid.Column="1" Margin="0,8,0,0" VerticalAlignment="Center"/>
                            </Grid>
                            <Grid Margin="0,8,0,0">
                                <Grid.ColumnDefinitions>
                                    <ColumnDefinition Width="*"/>
                                    <ColumnDefinition Width="Auto"/>
                                </Grid.ColumnDefinitions>
                                <TextBlock x:Name="TxtLangNote" Grid.Column="0" Text="" FontSize="12" Foreground="#64748B" TextWrapping="Wrap" VerticalAlignment="Center" Margin="0,0,10,0"/>
                                <Button x:Name="BtnLangRemove" Grid.Column="1" Style="{StaticResource LinkTextBtn}" Content="Remove packs" FontSize="12" FontWeight="SemiBold" Foreground="#C4B5D6" VerticalAlignment="Center"/>
                            </Grid>
                        </StackPanel>
                    </Border>

                    <StackPanel x:Name="ChecklistSection" Margin="0,0,0,4">
                        <Grid Margin="4,0,4,0">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="Auto"/>
                            </Grid.ColumnDefinitions>
                            <TextBlock x:Name="TxtReadyTitle" Grid.Column="0" Text="Ready?" FontSize="20" FontWeight="Bold" Foreground="#FFF7ED" VerticalAlignment="Center"/>
                            <Button x:Name="BtnReadyPcCheck" Grid.Column="1" Style="{StaticResource LinkTextBtn}" Content="PC Check" FontSize="13.5"/>
                        </Grid>

                        <!-- Row 1: Game folder -->
                        <Border BorderBrush="#3D2460" BorderThickness="0,0,0,1" Padding="0,4" MinHeight="50">
                            <Grid>
                                <Grid.ColumnDefinitions>
                                    <ColumnDefinition Width="52"/>
                                    <ColumnDefinition Width="*"/>
                                    <ColumnDefinition Width="Auto"/>
                                </Grid.ColumnDefinitions>
                                <Border x:Name="Badge1" Grid.Column="0" Width="38" Height="38" CornerRadius="7" Background="#1C1030" VerticalAlignment="Center" HorizontalAlignment="Left" RenderTransformOrigin="0.5,0.5">
                                    <Border.RenderTransform><SkewTransform AngleX="-12"/></Border.RenderTransform>
                                    <TextBlock Text="&#x2713;" FontSize="16" FontWeight="Bold" Foreground="#10B981" HorizontalAlignment="Center" VerticalAlignment="Center" RenderTransformOrigin="0.5,0.5">
                                        <TextBlock.RenderTransform><SkewTransform AngleX="12"/></TextBlock.RenderTransform>
                                    </TextBlock>
                                </Border>
                                <StackPanel Grid.Column="1" VerticalAlignment="Center" Margin="10,0,10,0">
                                    <TextBlock x:Name="LblStep1" Text="Game folder" FontSize="15.5" FontWeight="SemiBold" Foreground="#FFF7ED"/>
                                    <TextBlock x:Name="ValStep1" Text="Not set" FontSize="13.5" Foreground="#C4B5D6" TextTrimming="CharacterEllipsis" Margin="0,2,0,0"/>
                                </StackPanel>
                                <Button x:Name="ActStep1" Grid.Column="2" Style="{StaticResource SmallBtn}" Content="Choose" Height="32" Padding="14,0" FontSize="13" VerticalAlignment="Center"/>
                            </Grid>
                        </Border>

                        <!-- Row 2: PC profile -->
                        <Border BorderBrush="#3D2460" BorderThickness="0,0,0,1" Padding="0,4" MinHeight="50">
                            <Grid>
                                <Grid.ColumnDefinitions>
                                    <ColumnDefinition Width="52"/>
                                    <ColumnDefinition Width="*"/>
                                    <ColumnDefinition Width="Auto"/>
                                </Grid.ColumnDefinitions>
                                <Border x:Name="Badge2" Grid.Column="0" Width="38" Height="38" CornerRadius="7" Background="#1C1030" VerticalAlignment="Center" HorizontalAlignment="Left" RenderTransformOrigin="0.5,0.5">
                                    <Border.RenderTransform><SkewTransform AngleX="-12"/></Border.RenderTransform>
                                    <TextBlock Text="&#x2713;" FontSize="16" FontWeight="Bold" Foreground="#10B981" HorizontalAlignment="Center" VerticalAlignment="Center" RenderTransformOrigin="0.5,0.5">
                                        <TextBlock.RenderTransform><SkewTransform AngleX="12"/></TextBlock.RenderTransform>
                                    </TextBlock>
                                </Border>
                                <StackPanel Grid.Column="1" VerticalAlignment="Center" Margin="10,0,10,0">
                                    <TextBlock x:Name="LblStep2" Text="PC profile" FontSize="15.5" FontWeight="SemiBold" Foreground="#FFF7ED"/>
                                    <TextBlock x:Name="ValStep2" Text="Auto" FontSize="13.5" Foreground="#C4B5D6" TextTrimming="CharacterEllipsis" Margin="0,2,0,0"/>
                                </StackPanel>
                                <Button x:Name="ActStep2" Grid.Column="2" Style="{StaticResource SmallBtn}" Content="PC Check" Height="32" Padding="14,0" FontSize="13" VerticalAlignment="Center"/>
                            </Grid>
                        </Border>

                        <!-- Row 3: Steady frame pacing -->
                        <Border BorderBrush="#3D2460" BorderThickness="0,0,0,1" Padding="0,4" MinHeight="50">
                            <Grid>
                                <Grid.ColumnDefinitions>
                                    <ColumnDefinition Width="52"/>
                                    <ColumnDefinition Width="*"/>
                                    <ColumnDefinition Width="Auto"/>
                                </Grid.ColumnDefinitions>
                                <Border x:Name="Badge3" Grid.Column="0" Width="38" Height="38" CornerRadius="7" Background="#1C1030" VerticalAlignment="Center" HorizontalAlignment="Left" RenderTransformOrigin="0.5,0.5">
                                    <Border.RenderTransform><SkewTransform AngleX="-12"/></Border.RenderTransform>
                                    <TextBlock Text="&#x2713;" FontSize="16" FontWeight="Bold" Foreground="#10B981" HorizontalAlignment="Center" VerticalAlignment="Center" RenderTransformOrigin="0.5,0.5">
                                        <TextBlock.RenderTransform><SkewTransform AngleX="12"/></TextBlock.RenderTransform>
                                    </TextBlock>
                                </Border>
                                <StackPanel Grid.Column="1" VerticalAlignment="Center" Margin="10,0,10,0">
                                    <TextBlock x:Name="LblStep3" Text="Frame pacing" FontSize="15.5" FontWeight="SemiBold" Foreground="#FFF7ED"/>
                                    <TextBlock x:Name="ValStep3" Text="Precise" FontSize="13.5" Foreground="#C4B5D6" TextTrimming="CharacterEllipsis" Margin="0,2,0,0"/>
                                </StackPanel>
                                <Button x:Name="ActStep3" Grid.Column="2" Style="{StaticResource SmallBtn}" Content="Tune" Height="32" Padding="14,0" FontSize="13" VerticalAlignment="Center"/>
                            </Grid>
                        </Border>

                        <!-- Row 4: Performance log -->
                        <Border BorderBrush="#3D2460" BorderThickness="0,0,0,1" Padding="0,4" MinHeight="50">
                            <Grid>
                                <Grid.ColumnDefinitions>
                                    <ColumnDefinition Width="52"/>
                                    <ColumnDefinition Width="*"/>
                                    <ColumnDefinition Width="Auto"/>
                                </Grid.ColumnDefinitions>
                                <Border x:Name="Badge4" Grid.Column="0" Width="38" Height="38" CornerRadius="7" Background="#1C1030" VerticalAlignment="Center" HorizontalAlignment="Left" RenderTransformOrigin="0.5,0.5">
                                    <Border.RenderTransform><SkewTransform AngleX="-12"/></Border.RenderTransform>
                                    <TextBlock Text="&#x2713;" FontSize="16" FontWeight="Bold" Foreground="#10B981" HorizontalAlignment="Center" VerticalAlignment="Center" RenderTransformOrigin="0.5,0.5">
                                        <TextBlock.RenderTransform><SkewTransform AngleX="12"/></TextBlock.RenderTransform>
                                    </TextBlock>
                                </Border>
                                <StackPanel Grid.Column="1" VerticalAlignment="Center" Margin="10,0,10,0">
                                    <TextBlock x:Name="LblStep4" Text="Perf log" FontSize="15.5" FontWeight="SemiBold" Foreground="#FFF7ED"/>
                                    <TextBlock x:Name="ValStep4" Text="Ready" FontSize="13.5" Foreground="#C4B5D6" TextTrimming="CharacterEllipsis" Margin="0,2,0,0"/>
                                </StackPanel>
                                <Button x:Name="ActStep4" Grid.Column="2" Style="{StaticResource SmallBtn}" Content="Analyze" Height="32" Padding="14,0" FontSize="13" VerticalAlignment="Center"/>
                            </Grid>
                        </Border>

                        <TextBlock x:Name="TxtKeyHints" Text="" FontSize="13" Foreground="#64748B" TextWrapping="Wrap" Margin="4,8,4,0"/>
                    </StackPanel>
                </StackPanel>
            </ScrollViewer>

                <!-- Tab 4: backup / rollback -->
                <ScrollViewer x:Name="PageSafe" Grid.Column="1" Visibility="Collapsed" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled" HorizontalContentAlignment="Stretch" Focusable="False">
                    <StackPanel Margin="22,16,22,12">
                        <TextBlock x:Name="TxtSafeTitle" Text="สำรอง / ย้อนกลับ" FontSize="24" FontWeight="Bold" Foreground="#FFF7ED" Margin="0,0,0,12"/>
                        <Border Background="#F0190E2B" BorderBrush="#3D2460" BorderThickness="1" CornerRadius="12" Padding="16,12" Margin="0,0,0,12">
                            <StackPanel>
                                <Grid>
                                    <StackPanel Orientation="Horizontal">
                                        <TextBlock Text="&#xE72E;" FontFamily="Segoe MDL2 Assets" FontSize="18" Foreground="#10B981" VerticalAlignment="Center" Margin="0,0,10,0"/>
                                        <StackPanel>
                                            <TextBlock x:Name="TxtSafeCardTitle" Text="สำรองและย้อนกลับ" FontSize="15" FontWeight="Bold" Foreground="#FFF7ED"/>
                                            <TextBlock x:Name="TxtSafeCardSub" Text="ถ้าปรับแล้วไม่ถูกใจ ย้อนกลับได้ทันที" FontSize="12" Foreground="#C4B5D6"/>
                                        </StackPanel>
                                    </StackPanel>
                                    <Border x:Name="CrashBadge" HorizontalAlignment="Right" VerticalAlignment="Center" Background="#0F2A22" BorderBrush="#10B981" BorderThickness="1" CornerRadius="14" Padding="12,4">
                                        <StackPanel Orientation="Horizontal">
                                            <TextBlock Text="&#xE72E;" FontFamily="Segoe MDL2 Assets" FontSize="12" Foreground="#10B981" VerticalAlignment="Center" Margin="0,0,6,0"/>
                                            <TextBlock x:Name="TxtCrashBadge" Text="Crash Guard: พร้อม" FontSize="12.5" FontWeight="SemiBold" Foreground="#10B981" VerticalAlignment="Center"/>
                                        </StackPanel>
                                    </Border>
                                </Grid>
                                <Grid Margin="0,14,0,0">
                                    <StackPanel>
                                        <TextBlock x:Name="TxtCrashGuardLbl" Text="Crash Guard / Safe Mode อัตโนมัติ" FontSize="13.5" FontWeight="SemiBold" Foreground="#FFF7ED"/>
                                        <TextBlock x:Name="TxtCrashGuardNote" Text="เกมหลุดซ้ำ 2 ครั้งใน 5 นาที → ปิด tweak, คืนค่า INI ล่าสุด, เก็บ log (สำรอง INI อัตโนมัติทุกครั้งที่บันทึก, backups\ini)" FontSize="11.5" Foreground="#C4B5D6" TextWrapping="Wrap"/>
                                    </StackPanel>
                                    <CheckBox x:Name="TogCrashGuard" Style="{StaticResource Switch}" HorizontalAlignment="Right" VerticalAlignment="Center" ToolTip="เปิด/ปิด Crash Guard (ไม่ใช่การสำรอง INI ซึ่งทำงานอัตโนมัติเสมอ)"/>
                                </Grid>
                                <StackPanel Orientation="Horizontal" Margin="0,14,0,0">
                                    <Button x:Name="BtnRollbackNow" Style="{StaticResource SmallBtn}" Height="36" Padding="16,0" Margin="0,0,8,0">
                                        <StackPanel Orientation="Horizontal">
                                            <TextBlock Text="&#xE777;" FontFamily="Segoe MDL2 Assets" FontSize="13" VerticalAlignment="Center" Margin="0,0,8,0"/>
                                            <TextBlock x:Name="TxtRollbackNow" Text="คืนค่าเดิมทันที (Rollback)" FontSize="13" FontWeight="SemiBold" VerticalAlignment="Center"/>
                                        </StackPanel>
                                    </Button>
                                    <Button x:Name="BtnBackupNow" Style="{StaticResource SmallBtn}" Height="36" Padding="16,0" Margin="0,0,8,0" Content="สำรอง INI ตอนนี้"/>
                                    <Button x:Name="BtnResetSafe" Style="{StaticResource SmallBtn}" Height="36" Padding="16,0" Margin="0,0,8,0" Content="ลองอีกครั้ง (ออกจาก Safe Mode)" Visibility="Collapsed"/>
                                    <Button x:Name="BtnSysChecklistNow" Style="{StaticResource SmallBtn}" Height="36" Padding="16,0" Content="ตรวจระบบ (อ่านเท่านั้น)"/>
                                </StackPanel>
                                <TextBlock x:Name="TxtSafeReason" Text="" FontSize="12.5" Foreground="#FBBF24" Margin="0,10,0,0" TextWrapping="Wrap"/>
                                <TextBlock x:Name="TxtSafeStatus" Text="" FontSize="12.5" Foreground="#C4B5D6" Margin="0,6,0,0" TextWrapping="Wrap"/>
                            </StackPanel>
                        </Border>
                        <!-- P5: in-launcher guide and diagnostics export -->
                        <Border Background="#F0190E2B" BorderBrush="#3D2460" BorderThickness="1" CornerRadius="12" Padding="16,12" Margin="0,12,0,0">
                            <StackPanel>
                                <TextBlock x:Name="TxtGuideTitle" Text="คู่มือ: ตั้งค่า Windows + NVIDIA ให้ลื่นขึ้น" FontSize="14" FontWeight="SemiBold" Foreground="#FFF7ED"/>
                                <TextBlock x:Name="TxtGuideSub" Text="ติ๊กเมื่อทำแล้ว — launcher ไม่แก้ระบบให้เอง ทุกข้อเป็นทางเลือก" FontSize="11.5" Foreground="#C4B5D6" Margin="0,2,0,8"/>
                                <StackPanel x:Name="GuidePanel"/>
                                <StackPanel Orientation="Horizontal" Margin="0,10,0,0">
                                    <Button x:Name="BtnExportDiag" Style="{StaticResource SmallBtn}" Height="36" Padding="16,0" Margin="0,0,8,0" Content="ส่งออกข้อมูลวินิจฉัย (redact แล้ว)"/>
                                    <Button x:Name="BtnMinReq" Style="{StaticResource SmallBtn}" Height="36" Padding="16,0" Content="ตรวจขั้นต่ำของเครื่อง"/>
                                </StackPanel>
                                <TextBlock x:Name="TxtGuideNote" Text="" FontSize="12" Foreground="#C4B5D6" Margin="0,8,0,0" TextWrapping="Wrap"/>
                            </StackPanel>
                        </Border>
                        <Border Background="#F0190E2B" BorderBrush="#3D2460" BorderThickness="1" CornerRadius="12" Padding="16,12">
                            <StackPanel>
                                <TextBlock x:Name="TxtBackupListTitle" Text="ไฟล์สำรอง LnwZaTH.ini ล่าสุด" FontSize="14" FontWeight="SemiBold" Foreground="#FFF7ED" Margin="0,0,0,8"/>
                                <ListBox x:Name="LstBackups" Height="120" Background="#0F081A" Foreground="#FFF7ED" BorderBrush="#3D2460"/>
                                <Button x:Name="BtnRestoreSel" Style="{StaticResource SmallBtn}" Height="36" Padding="16,0" HorizontalAlignment="Left" Margin="0,10,0,0" Content="กู้คืน INI ที่เลือก"/>
                            </StackPanel>
                        </Border>
                    </StackPanel>
                </ScrollViewer>
            </Grid>

            <!-- Footer: safe mode badge + status + start game -->
            <Border Grid.Row="3" Background="#140B22" BorderBrush="#3D2460" BorderThickness="0,1,0,0">
                <Grid Margin="18,10,18,10">
                    <Grid.ColumnDefinitions>
                        <ColumnDefinition Width="Auto"/>
                        <ColumnDefinition Width="*"/>
                        <ColumnDefinition Width="Auto"/>
                    </Grid.ColumnDefinitions>
                    <Border x:Name="FootSafeBadge" Grid.Column="0" Background="#F0190E2B" BorderBrush="#3D2460" BorderThickness="1" CornerRadius="12" Padding="12,6" VerticalAlignment="Center" Cursor="Hand" ToolTip="เปิดหน้าสำรอง / ย้อนกลับ">
                        <StackPanel Orientation="Horizontal">
                            <TextBlock Text="&#xE72E;" FontFamily="Segoe MDL2 Assets" FontSize="22" Foreground="#EC4899" VerticalAlignment="Center" Margin="0,0,10,0"/>
                            <StackPanel VerticalAlignment="Center">
                                <TextBlock x:Name="TxtFootSafe" Text="Safe Mode" FontSize="14" FontWeight="Bold" Foreground="#FFF7ED"/>
                                <TextBlock x:Name="TxtFootSafeSub" Text="Backup &amp; Restore เปิดใช้งาน" FontSize="11.5" Foreground="#C4B5D6"/>
                            </StackPanel>
                        </StackPanel>
                    </Border>
                    <StackPanel Grid.Column="1" VerticalAlignment="Center" Margin="16,0,16,0">
                        <TextBlock x:Name="TxtFootStatus" Text="Ready." FontSize="14" FontWeight="Bold" Foreground="#FFF7ED" TextTrimming="CharacterEllipsis"/>
                        <TextBlock x:Name="TxtFootSub" Text="" FontSize="12" Foreground="#C4B5D6" TextTrimming="CharacterEllipsis" Margin="0,2,0,0"/>
                        <TextBlock x:Name="TxtPlaySub" Text="" FontSize="11.5" Foreground="#C4B5D6" TextTrimming="CharacterEllipsis" Margin="0,1,0,0"/>
                    </StackPanel>
                    <StackPanel Grid.Column="2" Orientation="Horizontal" VerticalAlignment="Center">
                        <Button x:Name="BtnSub" Style="{StaticResource SmallBtn}" Height="40" Padding="14,0" Margin="0,0,8,0">
                            <TextBlock x:Name="TxtSubLabel" Text="Thai subtitles" FontSize="13.5" FontWeight="SemiBold" VerticalAlignment="Center"/>
                        </Button>
                        <Button x:Name="BtnAdv" Style="{StaticResource SmallBtn}" Height="40" Padding="14,0" Margin="0,0,12,0">
                            <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
                                <TextBlock Text="&#x2699;" FontSize="14" Margin="0,0,7,0" VerticalAlignment="Center"/>
                                <TextBlock x:Name="TxtAdvLabel" Text="Advanced" FontSize="13.5" FontWeight="SemiBold" VerticalAlignment="Center"/>
                            </StackPanel>
                        </Button>
                        <Grid x:Name="CtaBar">
                            <Grid.Resources>
                                <ContextMenu x:Key="LaunchMenu" Style="{StaticResource DarkMenu}">
                                    <MenuItem Header="Prepare files only" Style="{StaticResource DarkMenuItem}"/>
                                    <MenuItem Header="Launch options (Advanced)" Style="{StaticResource DarkMenuItem}"/>
                                    <MenuItem Header="Analyze last session" Style="{StaticResource DarkMenuItem}"/>
                                </ContextMenu>
                            </Grid.Resources>
                            <StackPanel Orientation="Horizontal">
                                <Button x:Name="BtnPlay" Style="{StaticResource PlayBtn}">
                                    <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
                                        <TextBlock Text="&#xE7FC;" FontFamily="Segoe MDL2 Assets" FontSize="20" Margin="0,0,12,0" VerticalAlignment="Center"/>
                                        <TextBlock x:Name="TxtPlayLabel" Text="เริ่มเกม" FontSize="22" FontWeight="Bold" VerticalAlignment="Center"/>
                                    </StackPanel>
                                </Button>
                                <Button x:Name="BtnPlayMore" Style="{StaticResource MoreBtn}" Content="&#x25BE;" FontSize="13" FontWeight="Bold" Margin="6,0,0,0"/>
                            </StackPanel>
                        </Grid>
                    </StackPanel>
                </Grid>
            </Border>

            <!-- Guided tour overlay -->
            <Grid x:Name="TourOverlay" Grid.RowSpan="4" Visibility="Collapsed" Background="#C4050A10">
                <Canvas x:Name="TourCanvas" IsHitTestVisible="False">
                    <Border x:Name="TourRing" BorderBrush="#EC4899" BorderThickness="2" CornerRadius="9" Background="#26EC4899"/>
                </Canvas>
                <Border x:Name="TourCard" Width="400" HorizontalAlignment="Center" VerticalAlignment="Center"
                        Background="#F0190E2B" BorderBrush="#EC4899" BorderThickness="1.5" CornerRadius="10" Padding="18,16">
                    <StackPanel>
                        <TextBlock x:Name="TourCounter" Text="1/5" FontSize="12" FontWeight="SemiBold" Foreground="#EC4899" Margin="0,0,0,4"/>
                        <TextBlock x:Name="TourTitle" Text="Title" FontSize="17" FontWeight="Bold" Foreground="#FFF7ED" Margin="0,0,0,6"/>
                        <TextBlock x:Name="TourBody" Text="Body" FontSize="13.5" Foreground="#E9DDF2" TextWrapping="Wrap" LineHeight="21" Margin="0,0,0,14"/>
                        <Grid>
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="Auto"/>
                                <ColumnDefinition Width="Auto"/>
                            </Grid.ColumnDefinitions>
                            <Button x:Name="BtnTourSkip" Grid.Column="0" HorizontalAlignment="Left" Style="{StaticResource LinkTextBtn}" Foreground="#C4B5D6" FontSize="13" FontWeight="SemiBold" Content="Skip tour"/>
                            <Button x:Name="BtnTourBack" Grid.Column="1" Style="{StaticResource SmallBtn}" Content="Back" Height="34" Padding="16,0" Margin="0,0,8,0"/>
                            <Button x:Name="BtnTourNext" Grid.Column="2" Style="{StaticResource SmallBtn}" Background="#EC4899" Foreground="#04121A" Content="Next" Height="34" Padding="18,0"/>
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

    # Keep the window inside the work area on small or scaled screens.
    try {
        $wa = [System.Windows.SystemParameters]::WorkArea
        if ($win.Width -gt $wa.Width) { $win.Width = [math]::Max(760, $wa.Width - 16) }
        if ($win.Height -gt $wa.Height) { $win.Height = [math]::Max(520, $wa.Height - 16) }
        $win.WindowStartupLocation = 'Manual'
        $win.Left = $wa.Left + [math]::Max(0, ($wa.Width - $win.Width) / 2)
        $win.Top = $wa.Top + [math]::Max(0, ($wa.Height - $win.Height) / 2)
    } catch { }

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
    $elFolderPath = $win.FindName('TxtFolderPath')
    $badgePath = if (Test-Path -LiteralPath $pngFile) { $pngFile } elseif (Test-Path -LiteralPath $icoFile) { $icoFile } else { $null }
    if ($badgePath) {
        try {
            $bmpBadge = New-Object System.Windows.Media.Imaging.BitmapImage
            $bmpBadge.BeginInit(); $bmpBadge.UriSource = New-Object System.Uri($badgePath); $bmpBadge.CacheOption = 'OnLoad'; $bmpBadge.EndInit()
            $elBrandIcon.Source = $bmpBadge
            $elBrandIcon.Visibility = 'Visible'
            $brandLetter = $win.FindName('BrandLetter'); if ($brandLetter) { $brandLetter.Visibility = 'Collapsed' }
        } catch { }
    }

    # Optional home poster. Missing or unreadable file leaves the plain background.
    try {
        $posterFile = Join-Path $Root 'assets\lnwzath-poster.jpg'
        $posterBg = $win.FindName('HomePosterBg')
        $posterScrim = $win.FindName('HomePosterScrim')
        if ($posterBg -and (Test-Path -LiteralPath $posterFile)) {
            $bmpPoster = New-Object System.Windows.Media.Imaging.BitmapImage
            $bmpPoster.BeginInit()
            $bmpPoster.UriSource = New-Object System.Uri($posterFile)
            $bmpPoster.CacheOption = 'OnLoad'
            $bmpPoster.EndInit()
            $bmpPoster.Freeze()
            $posterBg.Source = $bmpPoster
            $posterHero = $win.FindName('HomePosterHero')
            if ($posterHero) { $posterHero.Source = $bmpPoster; $posterHero.Visibility = 'Visible' }
            $posterBg.Visibility = 'Visible'
            if ($posterScrim) { $posterScrim.Visibility = 'Visible' }
        }
    } catch { }

    # Grab named elements
    $elTitleStrip = $win.FindName('TitleStrip')
    $elHeader     = $win.FindName('HeaderBar')
    $elBtnLang    = $win.FindName('BtnLang')
    $elBtnTour    = $win.FindName('BtnTour')
    $elBtnGear    = $win.FindName('BtnGear')
    $elBtnMin     = $win.FindName('BtnMin')
    $elBtnClose   = $win.FindName('BtnClose')
    $elBtnNavPlay = $win.FindName('BtnNavPlay')
    $elBtnNavAdv  = $win.FindName('BtnNavAdv')
    $elBtnNavPc   = $win.FindName('BtnNavPc')
    $elTxtKicker  = $win.FindName('TxtHeroKicker')
    $elTxtVerdict = $win.FindName('TxtVerdictTitle')
    $elTxtHeroSub = $win.FindName('TxtHeroSub')
    $elTxtPcKick  = $win.FindName('TxtPcKicker')
    $elTxtKeyHints = $win.FindName('TxtKeyHints')
    $elTxtFootStat = $win.FindName('TxtFootStatus')
    $elTxtFootSub = $win.FindName('TxtFootSub')
    $elTxtPlaySub = $win.FindName('TxtPlaySub')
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
    $elTxtExpLine1 = $win.FindName('TxtExpLine1')
    $elTxtExpLine2 = $win.FindName('TxtExpLine2')
    $elTxtExpNote = $win.FindName('TxtExpNote')
    $elTxtPrewarm = $win.FindName('TxtPrewarm')
    $elCtaBar     = $win.FindName('CtaBar')
    $elBtnPlay    = $win.FindName('BtnPlay')
    $elBtnHomePlay = $win.FindName('BtnHomePlay')
    $elTxtPlay    = $win.FindName('TxtPlayLabel')
    $elBtnPlayMore = $win.FindName('BtnPlayMore')
    $elBtnAdv     = $win.FindName('BtnAdv')
    $elTxtAdv     = $win.FindName('TxtAdvLabel')
    $elBtnSub     = $win.FindName('BtnSub')
    $elTxtSub     = $win.FindName('TxtSubLabel')
    $elTourOv     = $win.FindName('TourOverlay')
    $elTourRing   = $win.FindName('TourRing')
    $elTourCard   = $win.FindName('TourCard')
    $elTourCnt    = $win.FindName('TourCounter')
    $elTourTitle  = $win.FindName('TourTitle')
    $elTourBody   = $win.FindName('TourBody')
    $elTourSkip   = $win.FindName('BtnTourSkip')
    $elTourBack   = $win.FindName('BtnTourBack')
    $elTourNext   = $win.FindName('BtnTourNext')
    $elLaunchMenu = $elCtaBar.FindResource('LaunchMenu')
    $elMenuPrepare = $elLaunchMenu.Items[0]
    $elMenuAdv     = $elLaunchMenu.Items[1]
    $elMenuAnalyze = $elLaunchMenu.Items[2]

    # Round 15: language pack controls + one option chip per subtitle language/level
    $elLangSec      = $win.FindName('LangSection')
    $elTxtLangTitle = $win.FindName('TxtLangTitle')
    $elTxtLangStat  = $win.FindName('TxtLangStatus')
    $elBtnLangLoad  = $win.FindName('BtnLangLoad')
    $elTxtMenuLang  = $win.FindName('TxtMenuLang')
    $elBtnMenuTh    = $win.FindName('BtnMenuTh')
    $elBtnMenuEn    = $win.FindName('BtnMenuEn')
    $elTxtSubLang   = $win.FindName('TxtSubLang')
    $elSubOpts      = $win.FindName('SubOptsPanel')
    $elTxtLangNote  = $win.FindName('TxtLangNote')
    $elBtnLangRem   = $win.FindName('BtnLangRemove')
    foreach ($subId in @('original', 'th-l1')) {
        $sb = New-Object System.Windows.Controls.Button
        $sb.Style = $win.FindResource('OptBtn')
        $sb.Tag = $subId
        $sb.Margin = New-Object System.Windows.Thickness(0, 0, 6, 6)
        $sb.Add_Click({
                param($sender, $ev)
                $cfg['sub_lang'] = [string]$sender.Tag
                try { Save-Ini $cfg } catch { }
                & $refreshMain
            })
        $script:subOptBtns[$subId] = $sb
        [void]$elSubOpts.Children.Add($sb)
    }

    # Flat palette brushes (frozen once; shared by every element update)
    $brBlue     = New-WpfBrush '#EC4899'
    $brBlueHi   = New-WpfBrush '#FBBF24'
    $brCtrl     = New-WpfBrush '#1C1030'
    $brCtrlHi   = New-WpfBrush '#2A1848'
    $brFg       = New-WpfBrush '#FFF7ED'
    $brMuted    = New-WpfBrush '#C4B5D6'
    $brSubtle   = New-WpfBrush '#64748B'
    $brLightBlu = New-WpfBrush '#FBBF24'
    $brOk       = New-WpfBrush '#10B981'
    $brWarn     = New-WpfBrush '#FBBF24'
    $brBad      = New-WpfBrush '#F87171'
    $brAccentFg = New-WpfBrush '#04121A'
    $brSlab     = New-WpfSlabBrush '#EC4899' '#EC4899'

    # State glyphs inside the slanted badge tiles: ok = check, warn = !, off = dash
    $setBadge = {
        param($badgeEl, [string]$state)
        $glyph = '?'; $ink = $brSubtle
        switch ($state) {
            'ok'   { $glyph = [string][char]0x2713; $ink = $brOk }
            'warn' { $glyph = '!'; $ink = $brWarn }
            'off'  { $glyph = [string][char]0x2013; $ink = $brSubtle }
        }
        $badgeEl.Background = $brCtrl
        $badgeEl.Child.Text = $glyph
        $badgeEl.Child.Foreground = $ink
    }

    # Paint one experience look slab from the current selection (no rebuild, no layout pass).
    $paintExpCard = {
        param($ent, [bool]$hover)
        $selected = ($cfg['experience'] -ne 'custom') -and ($cfg['experience'] -in @($ent.Exps))
        $accentHex = '#F43F5E'
        try { if ($ent.Card.LnwAccent) { $accentHex = [string]$ent.Card.LnwAccent } } catch { }
        if ($selected) {
            $ent.Card.BorderBrush = New-WpfBrush $accentHex
            $ent.Card.BorderThickness = New-Object System.Windows.Thickness(2)
            $ent.Card.Background = New-WpfBrush '#CC2A1233'
        } elseif ($hover) {
            $ent.Card.BorderBrush = New-WpfBrush $accentHex
            $ent.Card.Background = New-WpfBrush '#1C1030'
        } else {
            $ent.Card.BorderBrush = New-WpfBrush '#3D2460'
            $ent.Card.BorderThickness = New-Object System.Windows.Thickness(1.5)
            $ent.Card.Background = New-WpfBrush '#D8190E2B'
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
        if ($script:LnwDashState -and $script:LnwDashState.ShowPage) {
            if ($stepInfo.Target -eq $elChkSec) { & $script:LnwDashState.ShowPage 'adv' }
            elseif ($stepInfo.Target -eq $elExpSec) { & $script:LnwDashState.ShowPage 'budget' }
            elseif ($stepInfo.Target -eq $elHeroCard) { & $script:LnwDashState.ShowPage 'home' }
        }
        $elTourOv.Visibility = 'Visible'
        $elTourCnt.Text = '{0}/{1}' -f ($idx + 1), $tourSteps.Count
        $elTourTitle.Text = T $stepInfo.Title
        $elTourBody.Text = T $stepInfo.Body
        $elTourSkip.Content = T 'tour.skip'
        $elTourBack.Content = T 'tour.back'
        $elTourBack.Visibility = if ($idx -eq 0) { 'Collapsed' } else { 'Visible' }
        $elTourNext.Content = if ($idx -eq ($tourSteps.Count - 1)) { T 'tour.done' } else { T 'tour.next' }
        $elTourCard.VerticalAlignment = if ($stepInfo.CardPos -eq 'Top') { 'Top' } else { 'Bottom' }
        $elTourCard.Margin = if ($stepInfo.CardPos -eq 'Top') { New-Object System.Windows.Thickness(0, 104, 0, 0) } else { New-Object System.Windows.Thickness(0, 0, 0, 104) }
        $win.UpdateLayout()
        try {
            $tgt = $stepInfo.Target
            if ($tgt -eq $elBtnPlay -and $elBtnHomePlay -and $script:LnwDashState -and $script:LnwDashState.Page -eq 'home') { $tgt = $elBtnHomePlay }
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
        # Sidebar labels (the buttons hold icon + label panels, so only the label text changes).
        $navThai = ((Get-LnwLanguage) -eq 'th')
        $navHome = $win.FindName('TxtNavHome'); if ($navHome) { $navHome.Text = if ($navThai) { 'หน้าหลัก' } else { 'Home' } }
        $navBud = $win.FindName('TxtNavBudget'); if ($navBud) { $navBud.Text = if ($navThai) { 'ประสิทธิภาพ' } else { 'Performance' } }
        $navAdv = $win.FindName('TxtNavAdv'); if ($navAdv) { $navAdv.Text = if ($navThai) { 'ตั้งค่าขั้นสูง' } else { 'Advanced' } }
        $navSafe = $win.FindName('TxtNavSafe'); if ($navSafe) { $navSafe.Text = if ($navThai) { 'สำรอง / ย้อนกลับ' } else { 'Backup / Rollback' } }
        $navPc = $win.FindName('TxtNavPc'); if ($navPc) { $navPc.Text = if ($navThai) { 'ตรวจเครื่อง' } else { 'PC check' } }
        $navFolder = $win.FindName('TxtFolderLabel'); if ($navFolder) { $navFolder.Text = if ($navThai) { 'โฟลเดอร์เกม' } else { 'Game folder' } }
        $readyPill = $win.FindName('TxtReadyPill')
        if ($readyPill) { $readyPill.Text = if ($navThai) { 'พร้อมใช้งาน' } else { 'Ready' } }
        $elBtnNavAdv.ToolTip  = T 'ui.tip_adv'
        $elBtnNavPc.ToolTip   = T 'ui.tip_pc'
        $elBtnPlayMore.ToolTip = T 'ui.tip_more'
        $elMenuPrepare.Header = T 'ui.launch_prepare'
        $elMenuAdv.Header     = T 'ui.launch_options'
        $elMenuAnalyze.Header = T 'ui.launch_analyze'
        $elTxtKicker.Text  = T 'ui.hero_kicker'
        $elTxtHeroSub.Text = T 'main.subtitle'
        $elTxtPcKick.Text  = T 'ui.this_pc'
        $elTxtKeyHints.Text = T 'hint.keys'
        # Home female-lead picker (saved as protagonist; launcher-only until the engine supports a swap)
        $protNow = [string]$cfg['protagonist']; if ($protNow -notin @('lucia', 'mandy')) { $protNow = 'lucia' }
        $protLbl = $win.FindName('TxtHomeProtagonistLabel'); if ($protLbl) { $protLbl.Text = T 'home.protagonist_label' }
        $protNote = $win.FindName('TxtHomeProtagonistNote'); if ($protNote) { $protNote.Text = T 'home.protagonist_note' }
        $protPanel = $win.FindName('HomeProtagonistPanel'); if ($protPanel) { $protPanel.ToolTip = T 'home.protagonist_note' }
        $protLucia = $win.FindName('BtnHomeLucia')
        if ($protLucia) {
            $protLucia.Content = T 'home.protagonist_lucia'; $protLucia.ToolTip = T 'home.protagonist_note'
            if ($protNow -eq 'lucia') { $protLucia.Background = $brBlue; $protLucia.Foreground = $brAccentFg } else { $protLucia.Background = $brCtrl; $protLucia.Foreground = $brFg }
        }
        $protMandy = $win.FindName('BtnHomeMandy')
        if ($protMandy) {
            $protMandy.Content = T 'home.protagonist_mandy'; $protMandy.ToolTip = T 'home.protagonist_note'
            if ($protNow -eq 'mandy') { $protMandy.Background = $brBlue; $protMandy.Foreground = $brAccentFg } else { $protMandy.Background = $brCtrl; $protMandy.Foreground = $brFg }
        }

        # Hero hardware line
        # Header pill: "RTX 4070 12 GB • i5-9400F (6 คอร์) • RAM 32 GB" (memory always in GB).
        $shortGpu = ([string]$gpu.Name) -replace '^(NVIDIA|AMD)\s+', '' -replace '^GeForce\s+', '' -replace '^Radeon\s+', ''
        $gpuLabel = if ($gpu.VramGB -gt 0) { '{0} {1} GB' -f $shortGpu, $gpu.VramGB } else { $shortGpu }
        $elTxtGpu.Text = $gpuLabel
        $coreWord = if ((Get-LnwLanguage) -eq 'th') { 'คอร์' } else { 'cores' }
        $shortCpu = ([string]$Cpu.Name) -replace '^\d+(st|nd|rd|th) Gen\s+', '' -replace '^(Intel(\(R\))?|AMD)\s+', '' -replace '\(R\)|\(TM\)', '' -replace '\s+CPU\b', '' -replace '\s*@.*$', '' -replace '\s+', ' '
        $shortCpu = ($shortCpu -replace '^Core\s+', '').Trim()
        $specParts = @($gpuLabel; ('{0} ({1} {2})' -f $shortCpu, $Cpu.Cores, $coreWord); ('RAM {0} GB' -f $Cpu.RamGB))
        $elTxtGpu.Text = $specParts[0]
        $elTxtSpec.Text = ($specParts[1..2] -join '  •  ')

        # Folder state
        $gd = [string]$cfg['game_dir']
        $okGame = Test-GameDir $gd
        $elBtnChDir.ToolTip = if ($gd) { (T 'main.change_folder') + ': ' + $gd } else { T 'main.pick_folder' }
        if ($elFolderPath) { $elFolderPath.Text = if ($gd) { $gd } else { T 'ui.step1_unset' } }

        # Checklist headers & rows
        $elTxtReady.Text = T 'ui.ready_title'
        $elBtnReadyPc.Content = T 'ui.ready_pccheck'

        # Row 1: Game folder
        $elLbl1.Text = T 'ui.step1_name'
        $elVal1.Text = if ($okGame) { $gd } elseif ($gd) { T 'game.missing' $GameExeName } else { T 'ui.step1_unset' }
        $elVal1.Foreground = if ($okGame) { $brFg } elseif ($gd) { $brBad } else { $brMuted }
        $elAct1.Content = T 'ui.step1_act'
        & $setBadge $elBadge1 $(if ($okGame) { 'ok' } else { 'warn' })

        # Row 2: PC profile
        $elLbl2.Text = T 'ui.step2_name'
        $vendorTag = if ($gpu.IsNvidia) { if (Test-DlssDll) { 'NVIDIA · DLSS' } else { 'NVIDIA · FSR' } } else { if (Test-FsrDlls) { 'AMD · FSR' } else { 'AMD · Native' } }
        $elVal2.Text = '{0}  {2}  {1}' -f $vendorTag, $cfg['preset'], $dot
        $elAct2.Content = T 'ui.step2_act'
        & $setBadge $elBadge2 $(if ($script:guard.Level -eq 'ok') { 'ok' } else { 'warn' })

        # Row 3: Steady frame pacing
        $elLbl3.Text = T 'ui.step3_name'
        $planNow = Get-FpsPlan $cfg['max_fps'] $cfg['fps_mode'] $cfg['frame_generation'] 'auto' $cfg['preset']
        $fpsText = if ($planNow -and $planNow.FrameRate) { '{0} FPS' -f $planNow.FrameRate } else { '{0} FPS' -f $cfg['max_fps'] }
        $preciseOn = ($cfg['precise_pacing'] -ne '0')
        $elVal3.Text = if ($preciseOn) { T 'ui.pacing_precise' $fpsText } else { T 'ui.pacing_std' $fpsText }
        $elAct3.Content = T 'ui.step3_act'
        & $setBadge $elBadge3 'ok'

        # Row 4: Performance log
        $elLbl4.Text = T 'ui.step4_name'
        $lastSes = Get-LastSession
        $perfOn = ($cfg['perf_log'] -ne 'off' -and $cfg['perf_log'] -ne '0')
        $elVal4.Text = if ($lastSes) { T 'ui.step4_ready' } elseif ($perfOn) { T 'ui.step4_none' } else { T 'ui.step4_off' }
        $elVal4.Foreground = if ($lastSes) { $brOk } else { $brMuted }
        $elAct4.Content = T 'ui.step4_act'
        & $setBadge $elBadge4 $(if ($lastSes) { 'ok' } elseif ($perfOn) { 'warn' } else { 'off' })

        # Experience modes (preserving deduplication via Get-ExperienceGroups)
        $script:expSummary = @{}
        foreach ($expKey in $Experiences) { try { $script:expSummary[$expKey] = Get-ExperienceSummary $expKey $cfg $gpu $script:guard $Cpu } catch { } }
        $isCustom = ($cfg['experience'] -eq 'custom')
        if ($isCustom) { $elTxtExpNote.Text = T 'main.custom_note'; $elTxtExpNote.Foreground = $brWarn }
        elseif ($bnLine = Get-BottleneckLine $cfg $gpu $script:guard $Cpu) { $elTxtExpNote.Text = $bnLine; $elTxtExpNote.Foreground = $brLightBlu }
        elseif ($script:guard.CpuLimited) { $elTxtExpNote.Text = T 'main.cpu_limited'; $elTxtExpNote.Foreground = $brMuted }
        else { $elTxtExpNote.Text = '' }
        $elTxtExpNote.Visibility = if ($elTxtExpNote.Text) { 'Visible' } else { 'Collapsed' }
        $elTxtPrewarm.Text = T 'main.prewarm_note'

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

        # Summary lines for the currently selected experience
        $curSum = if ($isCustom) { Get-ExperienceSummary 'custom' $cfg $gpu $script:guard $Cpu } else { $script:expSummary[$cfg['experience']] }
        if ($curSum) {
            $elTxtExpLine1.Text = ConvertTo-LnwPhraseText ([string]$curSum.Line1)
            $elTxtExpLine2.Text = ConvertTo-LnwPhraseText ([string]$curSum.Line2)
            $elTxtExpLine1.Visibility = 'Visible'; $elTxtExpLine2.Visibility = 'Visible'
        } else {
            $elTxtExpLine1.Text = ''; $elTxtExpLine2.Text = ''
            $elTxtExpLine1.Visibility = 'Collapsed'; $elTxtExpLine2.Visibility = 'Collapsed'
        }

        # Build the slabs only when the text/groups change; selection changes only repaint.
        $sigParts = New-Object System.Collections.ArrayList
        [void]$sigParts.Add($langNow); [void]$sigParts.Add([string]$nGrp)
        for ($idx = 0; $idx -lt $nGrp; $idx++) {
            $grp = $script:expGroups[$idx]
            $sumObj = $script:expSummary[$grp.Exp]
            [void]$sigParts.Add($grp.Exp)
            [void]$sigParts.Add([string](T $grp.Title))
            if ($sumObj) { [void]$sigParts.Add([string]$sumObj.Line1); [void]$sigParts.Add([string]$sumObj.Line2) }
            [void]$sigParts.Add([string]($script:recommended -in $grp.Exps))
        }
        $sigNow = $sigParts -join '|'
        if ($sigNow -ne $script:expCardSig) {
            $script:expCardSig = $sigNow
            $script:expCards = @{}
            $elExpGrid.Children.Clear()
            $elExpGrid.Columns = [math]::Max(1, $nGrp)
            for ($idx = 0; $idx -lt $nGrp; $idx++) {
                $grp = $script:expGroups[$idx]
                $isRec = ($script:recommended -in $grp.Exps)

                $expKind = [string]$grp.Exp
                $accentHex = switch ($expKind) { 'smooth' { '#F59E0B' } 'quality' { '#A855F7' } 'ps5_fidelity30' { '#FBBF24' } default { '#F43F5E' } }
                $accentBrush = New-WpfBrush $accentHex
                $slab = New-Object System.Windows.Controls.Border
                $slab.CornerRadius = New-Object System.Windows.CornerRadius(14)
                $slab.Background = New-WpfBrush '#D8190E2B'
                $slab.BorderBrush = New-WpfBrush '#3D2460'
                $slab.BorderThickness = New-Object System.Windows.Thickness(1.5)
                $slab.MinHeight = 92
                $slab.Cursor = if ($nGrp -eq 1) { [System.Windows.Input.Cursors]::Arrow } else { [System.Windows.Input.Cursors]::Hand }
                $slab.Tag = $grp.Exp
                $slab.Margin = New-Object System.Windows.Thickness(0, 0, 12, 0)

                $inner = New-Object System.Windows.Controls.Border
                $inner.Padding = New-Object System.Windows.Thickness(14, 8, 14, 8)

                $col = New-Object System.Windows.Controls.StackPanel

                $rowG = New-Object System.Windows.Controls.Grid
                $c0 = New-Object System.Windows.Controls.ColumnDefinition
                $c0.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
                $c1 = New-Object System.Windows.Controls.ColumnDefinition
                $c1.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Auto)
                [void]$rowG.ColumnDefinitions.Add($c0)
                [void]$rowG.ColumnDefinitions.Add($c1)

                $titleText = switch ($expKind) {
                    'smooth' { if ((Get-LnwLanguage) -eq 'th') { 'ประหยัดสุด' } else { 'Most efficient' } }
                    'quality' { if ((Get-LnwLanguage) -eq 'th') { 'สวยสุด' } else { 'Best looking' } }
                    'balanced' { if ((Get-LnwLanguage) -eq 'th') { 'สมดุล' } else { 'Balanced' } }
                    default { T $grp.Title }
                }
                if ($nGrp -eq 1) { $titleText = T $grp.Title }
                $tTitle = New-Object System.Windows.Controls.TextBlock
                $tTitle.Text = $titleText
                $tTitle.FontSize = $(if ($expKind -eq 'ps5_fidelity30') { 14.5 } else { 18 }); $tTitle.FontWeight = 'Bold'
                $tTitle.Foreground = $accentBrush
                $tTitle.VerticalAlignment = 'Center'
                $tTitle.TextTrimming = 'CharacterEllipsis'
                [System.Windows.Controls.Grid]::SetColumn($tTitle, 0)
                [void]$rowG.Children.Add($tTitle)

                $recPill = $null; $recTxt = $null
                if ($isRec) {
                    $recPill = New-Object System.Windows.Controls.Border
                    $recPill.Background = New-WpfBrush '#3A2410'
                    $recPill.CornerRadius = New-Object System.Windows.CornerRadius(12)
                    $recPill.Padding = New-Object System.Windows.Thickness(10, 3, 10, 3)
                    $recPill.VerticalAlignment = 'Center'
                    $recPill.Margin = New-Object System.Windows.Thickness(8, 0, 0, 0)
                    $recTxt = New-Object System.Windows.Controls.TextBlock
                    $recTxt.Text = ([string][char]0x2605) + ' ' + (T 'ui.exp_rec_badge')
                    $recTxt.FontSize = 11.5; $recTxt.FontWeight = 'Bold'; $recTxt.Foreground = New-WpfBrush '#FBBF24'
                    $recPill.Child = $recTxt
                    [System.Windows.Controls.Grid]::SetColumn($recPill, 1)
                    [void]$rowG.Children.Add($recPill)
                }
                [void]$col.Children.Add($rowG)

                $descText = switch ($expKind) {
                    'smooth' { if ((Get-LnwLanguage) -eq 'th') { 'เหมาะสำหรับสเปกต่ำ เล่นลื่น ไม่แลค' } else { 'For lower-spec PCs: smooth play, fewer hitches' } }
                    'quality' { if ((Get-LnwLanguage) -eq 'th') { 'โหมดภาพสวยเต็มประสิทธิภาพ ทุกรายละเอียด' } else { 'Full picture detail' } }
                    'balanced' { if ((Get-LnwLanguage) -eq 'th') { 'สมดุลระหว่างภาพและความลื่นไหล' } else { 'Balance of picture and smoothness' } }
                    default { if ($grp.Desc) { T $grp.Desc } else { '' } }
                }
                if ($grp.Desc -and $nGrp -eq 1) { $descText = T $grp.Desc }
                $tDesc = New-Object System.Windows.Controls.TextBlock
                $tDesc.Text = $descText
                $tDesc.FontSize = 13; $tDesc.Foreground = New-WpfBrush '#E9DDF2'
                $tDesc.TextWrapping = 'Wrap'; $tDesc.Margin = New-Object System.Windows.Thickness(0, 4, 0, 0)
                [void]$col.Children.Add($tDesc)

                $pillText = ''
                if ($sumObj -and $sumObj.TotalFps) {
                    $pillText = if ($expKind -eq 'quality' -and [string]$cfg['fps_mode'] -eq 'native') { 'Native' } else { '{0} FPS' -f $sumObj.TotalFps }
                }
                if ($sumObj -and $expKind -eq 'smooth' -and $sumObj.TotalFps -and [int]$sumObj.TotalFps -le 45) { $pillText = '30-45 FPS' }
                $fpsPill = New-Object System.Windows.Controls.Border
                $fpsPill.BorderBrush = $accentBrush
                $fpsPill.BorderThickness = New-Object System.Windows.Thickness(1)
                $fpsPill.CornerRadius = New-Object System.Windows.CornerRadius(14)
                $fpsPill.Padding = New-Object System.Windows.Thickness(12, 4, 12, 4)
                $fpsPill.HorizontalAlignment = 'Left'
                $fpsPill.Margin = New-Object System.Windows.Thickness(0, 6, 0, 0)
                $fpsTxt = New-Object System.Windows.Controls.TextBlock
                $fpsTxt.Text = $pillText
                $fpsTxt.FontSize = 13; $fpsTxt.FontWeight = 'SemiBold'; $fpsTxt.Foreground = $accentBrush
                $fpsPill.Child = $fpsTxt
                if (-not $pillText) { $fpsPill.Visibility = 'Collapsed' }
                [void]$col.Children.Add($fpsPill)

                $inner.Child = $col
                $slab.Child = $inner
                $slab | Add-Member -NotePropertyName LnwAccent -NotePropertyValue $accentHex -Force
                $script:expCards[$grp.Exp] = @{ Card = $slab; Title = $tTitle; Pill = $recPill; PillText = $recTxt; Exps = @($grp.Exps) }
                if ($nGrp -gt 1) {
                    $slab.Add_MouseEnter({ param($sender, $ev)
                            $ent = $script:expCards[[string]$sender.Tag]
                            if ($ent) { & $paintExpCard $ent $true }
                        })
                    $slab.Add_MouseLeave({ param($sender, $ev)
                            $ent = $script:expCards[[string]$sender.Tag]
                            if ($ent) { & $paintExpCard $ent $false }
                        })
                    $slab.Add_MouseLeftButtonUp({
                            param($sender, $ev)
                            $chosen = [string]$sender.Tag
                            if ($chosen) {
                                Set-Experience $cfg $chosen $gpu $script:guard
                                try { Save-Ini $cfg } catch { }
                                & $refreshMain
                            }
                        })
                }
                [void]$elExpGrid.Children.Add($slab)
            }
        }
        foreach ($cardKey in @($script:expCards.Keys)) { & $paintExpCard $script:expCards[$cardKey] $false }

        # Health summary
        $exePath = Find-Exe
        $script:healthFix = 'pccheck'
        # Round 14: runtime files these settings will use (quick presence check, no hashing).
        $autoRtNow = ([string]$cfg['auto_runtimes'] -ne '0')
        $rtMissNow = @(); $rtBadNow = @()
        try {
            $prepNow = Get-IntendedPreparation $cfg $gpu $script:guard $Cpu
            if ($prepNow -and @($prepNow.Ids).Count -gt 0) {
                $rtNow = @(Get-RuntimeQuickStatus -Ids @($prepNow.Ids))
                $rtMissNow = @($rtNow | Where-Object { $_.State -eq 'missing' } | ForEach-Object { $_.Title })
                $rtBadNow = @($rtNow | Where-Object { $_.State -eq 'mismatch' } | ForEach-Object { $_.Title })
            }
        } catch { }
        if (-not $exePath) { $script:healthState = 'fail'; $elTxtHealth.Text = T 'health.no_exe' }
        elseif ($script:guard.Level -eq 'unsupported') { $script:healthState = 'fail'; $elTxtHealth.Text = T 'health.unsupported' $gpu.Name }
        elseif ($script:guard.Level -ne 'ok') { $script:healthState = 'warn'; $elTxtHealth.Text = T 'health.weak' }
        elseif (-not $okGame) { $script:healthState = 'warn'; $elTxtHealth.Text = T 'health.no_game'; $script:healthFix = 'folder' }
        elseif ($script:heapLow) { $script:healthState = 'warn'; $elTxtHealth.Text = T 'health.heap' (Get-NvHeapWanted $gpu); $script:healthFix = 'heap' }
        elseif ($rtBadNow.Count -gt 0) { $script:healthState = 'warn'; $elTxtHealth.Text = T 'health.runtime_mismatch' $rtBadNow.Count ($rtBadNow -join ', '); $script:healthFix = 'pccheck' }
        elseif ($rtMissNow.Count -gt 0 -and $autoRtNow) { $script:healthState = 'warn'; $elTxtHealth.Text = T 'health.runtime_missing' $rtMissNow.Count ($rtMissNow -join ', '); $script:healthFix = 'runtimes' }
        elseif ($gpu.IsNvidia -and -not (Test-DlssDll)) { $script:healthState = 'warn'; $elTxtHealth.Text = T 'health.no_dlss' }
        elseif (-not $gpu.IsNvidia -and -not (Test-FsrDlls)) { $script:healthState = 'warn'; $elTxtHealth.Text = T 'health.no_fsr' }
        else { $script:healthState = 'ok'; $elTxtHealth.Text = T 'health.ok' }
        $elHealthDot.Fill = switch ($script:healthState) { 'ok' { $brOk } 'fail' { $brBad } default { $brWarn } }
        $elBtnHFix.Content = switch ($script:healthFix) { 'folder' { T 'main.pick_folder' } 'heap' { T 'health.fix_heap' } 'runtimes' { T 'health.fix_runtimes' } default { T 'btn.pc_check' } }
        $elTxtVerdict.Text = if (-not $exePath) { T 'ui.hero_setup' } elseif (-not $okGame) { T 'ui.hero_pick' } else { T 'ui.hero_ready' }

        # Bottom CTA + action bar status
        $elTxtPlay.Text = T 'ui.btn_play'
        $elTxtAdv.Text = T 'ui.btn_advanced'
        $elTxtSub.Text = T 'ui.btn_sub'
        $elBtnPlay.IsEnabled = $okGame -and [bool]$exePath -and (-not $script:prepBusy)
        $elBtnPlayMore.IsEnabled = $elBtnPlay.IsEnabled
        if ($elBtnHomePlay) { $elBtnHomePlay.IsEnabled = $elBtnPlay.IsEnabled }
        $sumLine = if ($curSum) { '{0}  {2}  {1}' -f $curSum.Line1, $curSum.Line2, $dot } else { '' }
        if (-not $exePath) { $elTxtPlaySub.Text = T 'status.no_exe' }
        elseif (-not $okGame) { $elTxtPlaySub.Text = T 'status.pick_folder' }
        elseif ($script:prepBusy) { $elTxtPlaySub.Text = if ($script:prepStatus) { [string]$script:prepStatus } else { T 'prep.checking' } }
        elseif ($rtMissNow.Count -gt 0 -and $autoRtNow) { $elTxtPlaySub.Text = T 'prep.play_sub' ($rtMissNow -join ', ') }
        else { $elTxtPlaySub.Text = $sumLine }
        if ($script:prepBusy) { $elTxtFootStat.Text = if ($script:prepStatus) { [string]$script:prepStatus } else { T 'prep.checking' }; $elTxtFootStat.Foreground = $brFg }
        elseif (-not $exePath) { $elTxtFootStat.Text = T 'status.no_exe'; $elTxtFootStat.Foreground = $brWarn }
        elseif (-not $okGame) { $elTxtFootStat.Text = T 'status.pick_folder'; $elTxtFootStat.Foreground = $brWarn }
        else { $elTxtFootStat.Text = if ($planNow) { T 'status.ready' $planNow.Summary } else { T 'status.ready' $sumLine }; $elTxtFootStat.Foreground = $brFg }
        $elTxtFootSub.Text = if ($gd) { T 'status.game' $gd } else { T 'ui.step1_unset' }

        # Round 15 language packs: menu language, subtitle language/level, pack state
        $effMenu = if ([string]$cfg['menu_lang'] -eq 'auto') { $langNow } else { [string]$cfg['menu_lang'] }
        $elTxtLangTitle.Text = T 'lang.title'
        $elTxtMenuLang.Text  = T 'lang.menu'
        $elTxtSubLang.Text   = T 'lang.sub'
        $elBtnMenuTh.Content = T 'lang.menu_th'
        $elBtnMenuEn.Content = T 'lang.menu_en'
        if ($effMenu -eq 'th') { $elBtnMenuTh.Background = $brBlue; $elBtnMenuTh.Foreground = $brAccentFg; $elBtnMenuEn.Background = $brCtrl; $elBtnMenuEn.Foreground = $brFg }
        else { $elBtnMenuEn.Background = $brBlue; $elBtnMenuEn.Foreground = $brAccentFg; $elBtnMenuTh.Background = $brCtrl; $elBtnMenuTh.Foreground = $brFg }
        $curSub = [string]$cfg['sub_lang']
        if ($curSub -notin @('original', 'th-l1')) { $curSub = 'original' }
        foreach ($subId in @($script:subOptBtns.Keys)) {
            $sbBtn = $script:subOptBtns[$subId]
            $sbBtn.Content = T ('lang.sub_' + ($subId -replace '-', '_'))
            if ($subId -eq $curSub) { $sbBtn.Background = $brBlue; $sbBtn.Foreground = $brAccentFg }
            else { $sbBtn.Background = $brCtrl; $sbBtn.Foreground = $brFg }
        }
        $elBtnLangLoad.Content = if ($script:lpBusy) { T 'lang.loading' } else { T 'lang.load' }
        $elBtnLangLoad.IsEnabled = -not $script:lpBusy
        $elBtnLangRem.IsEnabled = -not $script:lpBusy
        $elBtnLangRem.Content = T 'lang.remove'
        $elTxtLangNote.Text = T 'lang.note'
        if ($script:lpStatus) {
            $elTxtLangStat.Text = [string]$script:lpStatus
            $elTxtLangStat.Foreground = if ($script:lpErr) { $brWarn } else { $brOk }
        } else {
            $instNow = Read-LnwLpInstalled $Root
            if (@($instNow.Keys).Count -eq 0) {
                $elTxtLangStat.Text = T 'lang.status_none'
                $elTxtLangStat.Foreground = $brMuted
            } else {
                $parts = @()
                foreach ($pk in @($instNow.Keys)) {
                    $ver = [string]$instNow[$pk].version
                    if ($pk -eq 'th-menu') { $parts += ('{0} v{1}' -f (T 'lang.pack_menu'), $ver) }
                    elseif ($pk -eq 'th-mod') { $parts += ('{0} v{1}' -f (T 'lang.pack_mod'), $ver) }
                    elseif ($pk -like 'th-sub-l*') { $parts += ('{0} v{1}' -f (T 'lang.pack_sub'), $ver) }
                    elseif ($pk -like 'th-story-l*') { $parts += ('{0} v{1}' -f (T 'lang.pack_story'), $ver) }
                    else { $parts += ('{0} v{1}' -f $pk, $ver) }
                }
                $elTxtLangStat.Text = T 'lang.status_ok' ($parts -join "  $dot  ")
                $elTxtLangStat.Foreground = $brOk
            }
        }
        # Keep the Performance tab estimate in sync with every change that refreshes the main window
        # (experience cards, CPU assist, Advanced window, language switch, ini restore...).
        # A saved change replaces any what-if preview.
        if ($script:LnwDashState -and $script:LnwDashState.ClearWhatIf) { try { & $script:LnwDashState.ClearWhatIf } catch { } }
        if ($script:LnwDashState -and $script:LnwDashState.UpdatePlan) { try { & $script:LnwDashState.UpdatePlan @{} } catch { } }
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
    # Round 14 pre-flight: check the runtime files these settings need (and the game folder's key files);
    # missing runtime files are fetched from pinned HTTPS sources with SHA-256 verification when
    # auto_runtimes=1. Returns $true when the launch may continue.
    $runPreflightAct = {
        param([switch]$ForLaunch)
        if ($script:prepBusy) { return $false }
        $autoRt = ([string]$cfg['auto_runtimes'] -ne '0')
        $prep = $null
        try { $prep = Get-IntendedPreparation $cfg $gpu $script:guard $Cpu } catch { $prep = $null }
        if (-not $prep) { return $true }
        $ids = @($prep.Ids)
        if ($ids.Count -eq 0) { return $true }
        $chk = @(Get-RuntimeQuickStatus -Ids $ids)
        $missing = @($chk | Where-Object { $_.State -eq 'missing' })
        if ($missing.Count -eq 0) {
            $badTitles = @($chk | Where-Object { $_.State -eq 'mismatch' } | ForEach-Object { $_.Title })
            if ($badTitles.Count -gt 0 -and -not $ForLaunch) {
                [void][System.Windows.Forms.MessageBox]::Show((T 'prep.adv_mismatch' ($badTitles -join ', ')), 'LnwZaTH', 'OK', 'Information')
            }
            return $true
        }
        $missTitles = @($missing | ForEach-Object { $_.Title })
        if (-not $autoRt) {
            if (-not $ForLaunch) { [void][System.Windows.Forms.MessageBox]::Show((T 'prep.auto_off' ($missTitles -join ', ')), 'LnwZaTH', 'OK', 'Information') }
            return $true
        }
        $script:prepBusy = $true
        $script:prepStatus = T 'prep.checking'
        $win.Cursor = [System.Windows.Input.Cursors]::Wait
        $null = & $refreshMain
        $elTxtFootStat.Text = [string]$script:prepStatus
        $elTxtPlaySub.Text = [string]$script:prepStatus
        [System.Windows.Forms.Application]::DoEvents()
        $progressUi = {
            param($info)
            $t = [string]$info.Title
            $line = switch ([string]$info.Phase) {
                'start' { T 'prep.fetching' $t }
                'download' { if ([int]$info.Percent -ge 0) { T 'prep.progress' $t ([int]$info.Percent) } else { T 'prep.fetching' $t } }
                'verify' { T 'prep.checking' }
                'extract' { T 'prep.extracting' $t }
                default { '' }
            }
            if ($line) { $script:prepStatus = [string]$line }
            $elTxtFootStat.Text = [string]$script:prepStatus
            $elTxtFootStat.Foreground = $brFg
            $elTxtPlaySub.Text = [string]$script:prepStatus
            [System.Windows.Forms.Application]::DoEvents()
        }
        $res = $null
        try {
            $res = Invoke-RuntimePreflight -Ids $ids -Cfg $cfg -GameDir ([string]$cfg['game_dir']) -OnProgress $progressUi
        } catch {
            $res = $null
        } finally {
            $script:prepBusy = $false
            $script:prepStatus = $null
            $win.Cursor = [System.Windows.Input.Cursors]::Arrow
        }
        if (-not $res) {
            $null = & $refreshMain
            if ($ForLaunch) {
                $ans0 = [System.Windows.Forms.MessageBox]::Show((T 'prep.launch_anyway' (T 'prep.err_other' '')), 'LnwZaTH', 'YesNo', 'Warning', 'Button2')
                return ($ans0 -eq [System.Windows.Forms.DialogResult]::Yes)
            }
            return $false
        }
        if (-not $res.Ok) {
            $why = @()
            foreach ($fl in @($res.Failed)) { $why += (T 'prep.failed' $fl.Title $fl.Message) }
            if (@($res.Missing).Count -gt 0) { $why += (T 'prep.still_missing' ((@($res.Missing)) -join ', ')) }
            foreach ($gi in @($res.GameIssues)) { if ($gi) { $why += [string]$gi } }
            $whyText = ($why -join "`r`n")
            $null = & $refreshMain
            if ($ForLaunch) {
                $ans1 = [System.Windows.Forms.MessageBox]::Show((T 'prep.launch_anyway' $whyText), 'LnwZaTH', 'YesNo', 'Warning', 'Button2')
                return ($ans1 -eq [System.Windows.Forms.DialogResult]::Yes)
            }
            [void][System.Windows.Forms.MessageBox]::Show($whyText, 'LnwZaTH', 'OK', 'Warning')
            return $false
        }
        $done = @($res.Installed)
        $null = & $refreshMain
        if (-not $ForLaunch) {
            if ($done.Count -gt 0) { [void][System.Windows.Forms.MessageBox]::Show((T 'prep.done_ok' $res.InstalledCount ($done -join ', ')), 'LnwZaTH', 'OK', 'Information') }
            elseif (@($res.GameIssues).Count -gt 0) { [void][System.Windows.Forms.MessageBox]::Show((@($res.GameIssues) -join "`r`n"), 'LnwZaTH', 'OK', 'Warning') }
            else { [void][System.Windows.Forms.MessageBox]::Show((T 'prep.none_needed'), 'LnwZaTH', 'OK', 'Information') }
        }
        return $true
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
    $dragWin = {
        param($sender, $ev)
        if ($ev.ButtonState -eq [System.Windows.Input.MouseButtonState]::Pressed) { try { $win.DragMove() } catch { } }
    }
    $elTitleStrip.Add_MouseLeftButtonDown($dragWin)
    $elHeader.Add_MouseLeftButtonDown($dragWin)
    $elBtnMin.Add_Click({ $win.WindowState = 'Minimized' })
    $elBtnClose.Add_Click({ $win.Close() })
    $elBtnLang.Add_Click({
        $nextLang = if ((Get-LnwLanguage) -eq 'th') { 'en' } else { 'th' }
        [void](Set-LnwLanguage $nextLang)
        $cfg['language'] = $nextLang
        $cfg['menu_lang'] = $nextLang
        try { Save-Ini $cfg } catch { }
        Update-Bindings
        & $refreshMain
        if ($elTourOv.Visibility -eq 'Visible') { & $updateTour }
    })
    # Round 15: menu language chip (also switches the launcher's own language), pack load/remove
    $setMenuLang = {
        param([string]$mLang)
        $cfg['menu_lang'] = $mLang
        [void](Set-LnwLanguage $mLang)
        $cfg['language'] = $mLang
        try { Save-Ini $cfg } catch { }
        Update-Bindings
        & $refreshMain
        if ($elTourOv.Visibility -eq 'Visible') { & $updateTour }
    }
    $elBtnMenuTh.Add_Click({ & $setMenuLang 'th' })
    $elBtnMenuEn.Add_Click({ & $setMenuLang 'en' })
    $elBtnLangLoad.Add_Click({
        if ($script:lpBusy) { return }
        $script:lpBusy = $true
        $script:lpErr = $false
        $script:lpStatus = T 'lang.loading'
        try { Save-Ini $cfg } catch { }
        $win.Cursor = [System.Windows.Input.Cursors]::Wait
        & $refreshMain
        [System.Windows.Forms.Application]::DoEvents()
        try {
            $res = Invoke-LnwLpLoad -Cfg $cfg -Root $Root
            if ($res.None) { $script:lpStatus = T 'lang.none_needed'; $script:lpErr = $false }
            elseif ($res.Ok) { $script:lpStatus = $null; $script:lpErr = $false }
            else { $script:lpStatus = T 'lang.status_err' ([string]$res.Error); $script:lpErr = $true }
        } catch {
            $script:lpStatus = T 'lang.status_err' ([string]$_.Exception.Message)
            $script:lpErr = $true
        } finally {
            $script:lpBusy = $false
            $win.Cursor = [System.Windows.Input.Cursors]::Arrow
        }
        & $refreshMain
    })
    $elBtnLangRem.Add_Click({
        if ($script:lpBusy) { return }
        $ansRem = [System.Windows.Forms.MessageBox]::Show((T 'lang.confirm_remove'), 'LnwZaTH', 'YesNo', 'Question', 'Button2')
        if ($ansRem -ne [System.Windows.Forms.DialogResult]::Yes) { return }
        try {
            $nRem = Remove-LnwLpPacks -Root $Root -GameDir ([string]$cfg['game_dir'])
            $script:lpStatus = T 'lang.removed' ([int]$nRem)
            $script:lpErr = $false
        } catch {
            $script:lpStatus = T 'lang.status_err' ([string]$_.Exception.Message)
            $script:lpErr = $true
        }
        & $refreshMain
    })
    $elBtnTour.Add_Click({ $script:tourStep = 0; & $updateTour })
    $elBtnGear.Add_Click({ & $openAdvAct })
    # Sidebar Advanced opens the Pro Mode tab (Initialize-LnwDash). The old Advanced window stays on BtnAdv / BtnGear / BtnOpenAdv.
    $elBtnNavPc.Add_Click({ & $openPcCheckAct })
    $elBtnAdv.Add_Click({ & $openAdvAct })
    $elBtnSub.Add_Click({
        $subExe = Join-Path $Root 'bin\LnwZaTH-Sub.exe'
        if (Test-Path -LiteralPath $subExe) { Start-Process -FilePath $subExe }
    })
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
            'runtimes' { [void](& $runPreflightAct) }
            default { & $openPcCheckAct }
        }
    })
    $elBtnPlay.Add_Click({
        if (-not $elBtnPlay.IsEnabled -or $script:prepBusy) { return }
        $canGo = & $runPreflightAct -ForLaunch
        if ($canGo -eq $true) { $script:LnwPreflightDone = $true; $script:launch = $true; $win.Close() }
    })
    if ($elBtnHomePlay) {
        # Home showcase Play button runs the same launch handler as the footer Play button.
        $elBtnHomePlay.Add_Click({
            if (-not $elBtnPlay.IsEnabled -or $script:prepBusy) { return }
            $elBtnPlay.RaiseEvent((New-Object System.Windows.RoutedEventArgs ([System.Windows.Controls.Button]::ClickEvent)))
        }.GetNewClosure())
    }
    # Home female-lead picker: saves the choice in LnwZaTH.ini (protagonist=lucia|mandy)
    $elBtnHomeLucia = $win.FindName('BtnHomeLucia')
    if ($elBtnHomeLucia) {
        $elBtnHomeLucia.Add_Click({
            $cfg['protagonist'] = 'lucia'
            try { Save-Ini $cfg } catch { }
            & $refreshMain
        })
    }
    $elBtnHomeMandy = $win.FindName('BtnHomeMandy')
    if ($elBtnHomeMandy) {
        $elBtnHomeMandy.Add_Click({
            $cfg['protagonist'] = 'mandy'
            try { Save-Ini $cfg } catch { }
            & $refreshMain
        })
    }
    $elBtnPlayMore.Add_Click({
        if (-not $elBtnPlayMore.IsEnabled) { return }
        $elLaunchMenu.PlacementTarget = $elBtnPlayMore
        $elLaunchMenu.Placement = [System.Windows.Controls.Primitives.PlacementMode]::Top
        $elLaunchMenu.IsOpen = $true
    })
    $elMenuPrepare.Add_Click({ [void](& $runPreflightAct) })
    $elMenuAdv.Add_Click({ & $openAdvAct })
    $elMenuAnalyze.Add_Click({ & $runAnalyzeAct })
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
    if (Get-Command Initialize-LnwDash -ErrorAction SilentlyContinue) {
        try { Initialize-LnwDash $win $cfg $gpu $refreshMain }
        catch {
            # Never leave the dashboard failure silent: write the reason to logs\launcher-error.txt and keep the old UI usable.
            try {
                $dashErrDir = Join-Path $PSScriptRoot 'logs'; if (-not (Test-Path -LiteralPath $dashErrDir)) { New-Item -ItemType Directory -Path $dashErrDir -Force | Out-Null }
                [IO.File]::AppendAllText((Join-Path $dashErrDir 'launcher-error.txt'), ("{0}`r`nDASHBOARD: {1}`r`n{2}`r`n" -f (Get-Date -Format s), $_.Exception.Message, $_.ScriptStackTrace), (New-Object System.Text.UTF8Encoding($true)))
            } catch { }
        }
    }
    [void]$win.ShowDialog()
    Save-Ini $cfg
    return $script:launch
}
