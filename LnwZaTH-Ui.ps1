# LnwZaTH WPF Launcher UI (Round 15 - Flat Slab)
# Flat borderless dark shell: single centered canvas, slanted slabs only for the active nav tab,
# the chosen experience mode and the PLAY button. Warm charcoal (#0C0B0A / #141210 / #1C1917),
# orange accent (#F97316) with dark ink (#170A02). Built natively in WPF: no WebView, no browser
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
        Title="LnwZaTH" Width="1100" Height="800" MinWidth="920" MinHeight="620"
        WindowStartupLocation="CenterScreen" WindowStyle="None"
        AllowsTransparency="False" ResizeMode="CanResize" Background="#0C0B0A"
        Foreground="#F5F2EE" FontSize="13"
        TextOptions.TextFormattingMode="Display" TextOptions.TextRenderingMode="ClearType"
        UseLayoutRounding="True" SnapsToDevicePixels="True">
    <sh:WindowChrome.WindowChrome>
        <sh:WindowChrome CaptionHeight="0" ResizeBorderThickness="6" CornerRadius="0" GlassFrameThickness="0" UseAeroCaptionButtons="False"/>
    </sh:WindowChrome.WindowChrome>
    <Window.Resources>
        <!-- Flat window buttons in the thin title strip -->
        <Style x:Key="WinBtn" TargetType="Button">
            <Setter Property="Background" Value="Transparent"/>
            <Setter Property="Foreground" Value="#A89F96"/>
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
                                <Setter TargetName="bd" Property="Background" Value="#1C1917"/>
                                <Setter Property="Foreground" Value="#F5F2EE"/>
                            </Trigger>
                            <Trigger Property="IsPressed" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#26221F"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
        <Style x:Key="WinCloseBtn" TargetType="Button">
            <Setter Property="Background" Value="Transparent"/>
            <Setter Property="Foreground" Value="#A89F96"/>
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
            <Setter Property="Foreground" Value="#A89F96"/>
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
                                <Setter TargetName="slab" Property="Background" Value="#1C1917"/>
                                <Setter Property="Foreground" Value="#F5F2EE"/>
                            </Trigger>
                            <Trigger Property="IsPressed" Value="True">
                                <Setter TargetName="slab" Property="Background" Value="#141210"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
        <!-- Slanted slab nav tab (active: orange gradient with dark ink) -->
        <Style x:Key="NavSlabOn" TargetType="Button">
            <Setter Property="Background" Value="Transparent"/>
            <Setter Property="Foreground" Value="#170A02"/>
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
                                        <GradientStop Color="#FB923C" Offset="0"/>
                                        <GradientStop Color="#F97316" Offset="0.6"/>
                                        <GradientStop Color="#EA6A0F" Offset="1"/>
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
            <Setter Property="Background" Value="#1C1917"/>
            <Setter Property="Foreground" Value="#F5F2EE"/>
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
                                <Setter TargetName="bd" Property="Background" Value="#26221F"/>
                                <Setter Property="Foreground" Value="#FFFFFF"/>
                            </Trigger>
                            <Trigger Property="IsPressed" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#141210"/>
                            </Trigger>
                            <Trigger Property="IsEnabled" Value="False">
                                <Setter TargetName="bd" Property="Background" Value="#141210"/>
                                <Setter Property="Foreground" Value="#736A62"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <!-- Language option chip (menu TH/EN, subtitle language + level pickers) -->
        <Style x:Key="OptBtn" TargetType="Button">
            <Setter Property="Background" Value="#1C1917"/>
            <Setter Property="Foreground" Value="#F5F2EE"/>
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
            <Setter Property="Foreground" Value="#A89F96"/>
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
                                <Setter TargetName="bd" Property="Background" Value="#1C1917"/>
                                <Setter Property="Foreground" Value="#F5F2EE"/>
                            </Trigger>
                            <Trigger Property="IsPressed" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#26221F"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <!-- Underlined text link (Change folder, PC check links, tour skip) -->
        <Style x:Key="LinkTextBtn" TargetType="Button">
            <Setter Property="Background" Value="Transparent"/>
            <Setter Property="Foreground" Value="#F5F2EE"/>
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
                                <Setter Property="Foreground" Value="#FDBA74"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <!-- Wide PLAY slab (primary call to action) -->
        <Style x:Key="PlayBtn" TargetType="Button">
            <Setter Property="Background" Value="Transparent"/>
            <Setter Property="Foreground" Value="#170A02"/>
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
                                        <GradientStop Color="#FB923C" Offset="0"/>
                                        <GradientStop Color="#F97316" Offset="0.6"/>
                                        <GradientStop Color="#EA6A0F" Offset="1"/>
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
                                <Setter TargetName="slab" Property="Background" Value="#1C1917"/>
                                <Setter TargetName="hi" Property="Visibility" Value="Collapsed"/>
                                <Setter Property="Foreground" Value="#736A62"/>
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
            <Setter Property="Foreground" Value="#170A02"/>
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
                                        <GradientStop Color="#FB923C" Offset="0"/>
                                        <GradientStop Color="#F97316" Offset="0.6"/>
                                        <GradientStop Color="#EA6A0F" Offset="1"/>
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
                                <Setter TargetName="slab" Property="Background" Value="#1C1917"/>
                                <Setter TargetName="hi" Property="Visibility" Value="Collapsed"/>
                                <Setter Property="Foreground" Value="#736A62"/>
                                <Setter Property="Cursor" Value="Arrow"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <!-- Dark flat context menu -->
        <Style x:Key="DarkMenu" TargetType="ContextMenu">
            <Setter Property="Background" Value="#141210"/>
            <Setter Property="Foreground" Value="#F5F2EE"/>
            <Setter Property="BorderBrush" Value="#433B35"/>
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
            <Setter Property="Foreground" Value="#F5F2EE"/>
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
                                <Setter TargetName="bd" Property="Background" Value="#26221F"/>
                            </Trigger>
                            <Trigger Property="IsEnabled" Value="False">
                                <Setter Property="Foreground" Value="#736A62"/>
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
                                                <Border Background="#433B35" CornerRadius="4" Margin="1,0"/>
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
    </Window.Resources>

    <Border x:Name="OuterFrame" Background="#0C0B0A" BorderBrush="#1F1B18" BorderThickness="1">
        <Grid x:Name="RootGrid" ClipToBounds="True">
            <Grid.RowDefinitions>
                <RowDefinition Height="30"/>
                <RowDefinition Height="58"/>
                <RowDefinition Height="*"/>
                <RowDefinition Height="Auto"/>
            </Grid.RowDefinitions>

            <!-- Thin title strip: drag area + flat window buttons -->
            <Grid x:Name="TitleStrip" Grid.Row="0" Background="#0C0B0A">
                <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Center">
                    <Button x:Name="BtnMin" Style="{StaticResource WinBtn}" Content="&#x2014;"/>
                    <Button x:Name="BtnClose" Style="{StaticResource WinCloseBtn}" Content="&#x2715;"/>
                </StackPanel>
            </Grid>

            <!-- Top bar: brand + slab nav tabs + tools -->
            <Border Grid.Row="1" Background="#0C0B0A" BorderBrush="#1F1B18" BorderThickness="0,0,0,1">
                <Grid x:Name="HeaderBar" Background="Transparent" Margin="22,0,12,0">
                    <Grid.ColumnDefinitions>
                        <ColumnDefinition Width="Auto"/>
                        <ColumnDefinition Width="Auto"/>
                        <ColumnDefinition Width="*"/>
                        <ColumnDefinition Width="Auto"/>
                    </Grid.ColumnDefinitions>
                    <StackPanel Grid.Column="0" Orientation="Horizontal" VerticalAlignment="Center" Margin="0,0,24,0">
                        <Image x:Name="BrandIcon" Width="30" Height="30" Margin="0,0,10,0" RenderOptions.BitmapScalingMode="HighQuality"/>
                        <TextBlock Text="LnwZaTH" FontSize="24" FontWeight="Bold" FontStyle="Italic" Foreground="#F5F2EE" VerticalAlignment="Center"/>
                    </StackPanel>
                    <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center">
                        <Button x:Name="BtnNavPlay" Style="{StaticResource NavSlabOn}" Content="Play"/>
                        <Button x:Name="BtnNavAdv" Style="{StaticResource NavSlab}" Content="Advanced"/>
                        <Button x:Name="BtnNavPc" Style="{StaticResource NavSlab}" Content="PC check"/>
                    </StackPanel>
                    <StackPanel Grid.Column="3" Orientation="Horizontal" VerticalAlignment="Center">
                        <Button x:Name="BtnLang" Style="{StaticResource SmallBtn}" Content="TH / EN" Height="32" Padding="12,0" FontSize="12.5" Margin="0,0,4,0"/>
                        <Button x:Name="BtnTour" Style="{StaticResource GhostBtn}" Content="?" FontWeight="Bold" FontSize="15" Margin="0,0,1,0"/>
                        <Button x:Name="BtnGear" Style="{StaticResource GhostBtn}" Content="&#x2699;" FontSize="15"/>
                    </StackPanel>
                </Grid>
            </Border>

            <!-- Single centered canvas -->
            <ScrollViewer Grid.Row="2" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled" HorizontalContentAlignment="Stretch" Focusable="False">
                <StackPanel MaxWidth="980" Margin="28,12,28,10">

                    <!-- Verdict headline + this PC block -->
                    <Grid Margin="0,0,0,12">
                        <Grid.ColumnDefinitions>
                            <ColumnDefinition Width="*"/>
                            <ColumnDefinition Width="Auto"/>
                        </Grid.ColumnDefinitions>
                        <StackPanel Grid.Column="0" VerticalAlignment="Top" Margin="0,0,16,0">
                            <TextBlock x:Name="TxtHeroKicker" Text="PLAY" FontSize="12" FontWeight="Bold" Foreground="#FDBA74"/>
                            <TextBlock x:Name="TxtVerdictTitle" Text="Ready when you are." FontSize="30" FontWeight="Bold" Foreground="#F5F2EE" TextWrapping="Wrap" Margin="0,3,0,0"/>
                            <TextBlock x:Name="TxtHeroSub" Text="" FontSize="14" Foreground="#A89F96" TextWrapping="Wrap" LineHeight="20" Margin="0,6,0,0"/>
                        </StackPanel>
                        <Border x:Name="HeroCard" Grid.Column="1" Background="Transparent" Margin="16,2,0,0" VerticalAlignment="Top">
                            <StackPanel HorizontalAlignment="Right">
                                <TextBlock x:Name="TxtPcKicker" Text="THIS PC" FontSize="11" FontWeight="Bold" Foreground="#736A62" HorizontalAlignment="Right"/>
                                <TextBlock x:Name="TxtGpuName" Text="GPU" FontSize="16" FontWeight="Bold" Foreground="#F5F2EE" HorizontalAlignment="Right" TextAlignment="Right" TextTrimming="CharacterEllipsis" MaxWidth="360" Margin="0,3,0,0"/>
                                <TextBlock x:Name="TxtPcSpec" Text="CPU  ·  RAM" FontSize="12.5" Foreground="#A89F96" HorizontalAlignment="Right" TextAlignment="Right" TextWrapping="Wrap" LineHeight="18" MaxWidth="360" Margin="0,3,0,0"/>
                                <Button x:Name="BtnChangeFolder" Style="{StaticResource LinkTextBtn}" Content="Change folder" HorizontalAlignment="Right" FontSize="13" Margin="0,6,0,0"/>
                            </StackPanel>
                        </Border>
                    </Grid>

                    <!-- Health summary line -->
                    <Border x:Name="HealthBanner" Background="#141210" CornerRadius="8" Padding="12,8" Margin="0,0,0,14">
                        <Grid>
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="Auto"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="Auto"/>
                            </Grid.ColumnDefinitions>
                            <Ellipse x:Name="HealthDot" Grid.Column="0" Width="8" Height="8" Fill="#4ADE80" VerticalAlignment="Center" Margin="0,0,10,0"/>
                            <TextBlock x:Name="TxtHealth" Grid.Column="1" Text="Ready" FontSize="14" Foreground="#E7E1DA" VerticalAlignment="Center" TextWrapping="Wrap" LineHeight="19"/>
                            <Button x:Name="BtnHealthFix" Grid.Column="2" Style="{StaticResource SmallBtn}" Content="PC check" Height="30" Padding="12,0" FontSize="12.5" VerticalAlignment="Center" Margin="10,0,0,0"/>
                        </Grid>
                    </Border>

                    <!-- Experience mode: slanted look slabs -->
                    <StackPanel x:Name="ExpSection" Margin="0,0,0,12">
                        <TextBlock x:Name="TxtExpTitle" Text="Experience mode" FontSize="19" FontWeight="Bold" Foreground="#F5F2EE" Margin="4,0,0,9"/>
                        <UniformGrid x:Name="ExpGrid" Rows="1" Columns="3"/>
                        <TextBlock x:Name="TxtExpLine1" Text="" FontSize="14.5" FontWeight="SemiBold" Foreground="#F5F2EE" Margin="4,10,0,0" TextWrapping="Wrap"/>
                        <TextBlock x:Name="TxtExpLine2" Text="" FontSize="13.5" Foreground="#A89F96" Margin="4,3,0,0" TextWrapping="Wrap"/>
                        <TextBlock x:Name="TxtExpNote" Text="" FontSize="13" Foreground="#FDBA74" Margin="4,7,0,0" TextWrapping="Wrap"/>
                        <TextBlock x:Name="TxtPrewarm" Text="" FontSize="12.5" Foreground="#736A62" Margin="4,5,0,0" TextWrapping="Wrap"/>
                    </StackPanel>

                    <!-- Language packs: menu language + subtitle language/level, loaded from the pack repository -->
                    <Border x:Name="LangSection" Background="#141210" CornerRadius="8" Padding="14,10" Margin="0,0,0,12">
                        <StackPanel>
                            <Grid>
                                <Grid.ColumnDefinitions>
                                    <ColumnDefinition Width="Auto"/>
                                    <ColumnDefinition Width="*"/>
                                    <ColumnDefinition Width="Auto"/>
                                </Grid.ColumnDefinitions>
                                <TextBlock x:Name="TxtLangTitle" Grid.Column="0" Text="Language" FontSize="16" FontWeight="Bold" Foreground="#F5F2EE" VerticalAlignment="Center"/>
                                <TextBlock x:Name="TxtLangStatus" Grid.Column="1" Text="" FontSize="13" Foreground="#A89F96" VerticalAlignment="Center" TextTrimming="CharacterEllipsis" Margin="12,0,10,0"/>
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
                                <TextBlock x:Name="TxtMenuLang" Grid.Row="0" Grid.Column="0" Text="Menu" FontSize="13" Foreground="#A89F96" VerticalAlignment="Center"/>
                                <StackPanel Grid.Row="0" Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center">
                                    <Button x:Name="BtnMenuTh" Style="{StaticResource OptBtn}" Content="TH" Margin="0,0,6,0"/>
                                    <Button x:Name="BtnMenuEn" Style="{StaticResource OptBtn}" Content="EN" Margin="0,0,6,0"/>
                                </StackPanel>
                                <TextBlock x:Name="TxtSubLang" Grid.Row="1" Grid.Column="0" Text="Subtitles" FontSize="13" Foreground="#A89F96" VerticalAlignment="Center" Margin="0,8,0,0"/>
                                <WrapPanel x:Name="SubOptsPanel" Grid.Row="1" Grid.Column="1" Margin="0,8,0,0" VerticalAlignment="Center"/>
                            </Grid>
                            <Grid Margin="0,8,0,0">
                                <Grid.ColumnDefinitions>
                                    <ColumnDefinition Width="*"/>
                                    <ColumnDefinition Width="Auto"/>
                                </Grid.ColumnDefinitions>
                                <TextBlock x:Name="TxtLangNote" Grid.Column="0" Text="" FontSize="12" Foreground="#736A62" TextWrapping="Wrap" VerticalAlignment="Center" Margin="0,0,10,0"/>
                                <Button x:Name="BtnLangRemove" Grid.Column="1" Style="{StaticResource LinkTextBtn}" Content="Remove packs" FontSize="12" FontWeight="SemiBold" Foreground="#A89F96" VerticalAlignment="Center"/>
                            </Grid>
                        </StackPanel>
                    </Border>

                    <!-- Readiness checklist: flat fact rows -->
                    <StackPanel x:Name="ChecklistSection" Margin="0,0,0,4">
                        <Grid Margin="4,0,4,0">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="Auto"/>
                            </Grid.ColumnDefinitions>
                            <TextBlock x:Name="TxtReadyTitle" Grid.Column="0" Text="Ready?" FontSize="20" FontWeight="Bold" Foreground="#F5F2EE" VerticalAlignment="Center"/>
                            <Button x:Name="BtnReadyPcCheck" Grid.Column="1" Style="{StaticResource LinkTextBtn}" Content="PC Check" FontSize="13.5"/>
                        </Grid>

                        <!-- Row 1: Game folder -->
                        <Border BorderBrush="#2A2522" BorderThickness="0,0,0,1" Padding="0,4" MinHeight="50">
                            <Grid>
                                <Grid.ColumnDefinitions>
                                    <ColumnDefinition Width="52"/>
                                    <ColumnDefinition Width="*"/>
                                    <ColumnDefinition Width="Auto"/>
                                </Grid.ColumnDefinitions>
                                <Border x:Name="Badge1" Grid.Column="0" Width="38" Height="38" CornerRadius="7" Background="#1C1917" VerticalAlignment="Center" HorizontalAlignment="Left" RenderTransformOrigin="0.5,0.5">
                                    <Border.RenderTransform><SkewTransform AngleX="-12"/></Border.RenderTransform>
                                    <TextBlock Text="&#x2713;" FontSize="16" FontWeight="Bold" Foreground="#4ADE80" HorizontalAlignment="Center" VerticalAlignment="Center" RenderTransformOrigin="0.5,0.5">
                                        <TextBlock.RenderTransform><SkewTransform AngleX="12"/></TextBlock.RenderTransform>
                                    </TextBlock>
                                </Border>
                                <StackPanel Grid.Column="1" VerticalAlignment="Center" Margin="10,0,10,0">
                                    <TextBlock x:Name="LblStep1" Text="Game folder" FontSize="15.5" FontWeight="SemiBold" Foreground="#F5F2EE"/>
                                    <TextBlock x:Name="ValStep1" Text="Not set" FontSize="13.5" Foreground="#A89F96" TextTrimming="CharacterEllipsis" Margin="0,2,0,0"/>
                                </StackPanel>
                                <Button x:Name="ActStep1" Grid.Column="2" Style="{StaticResource SmallBtn}" Content="Choose" Height="32" Padding="14,0" FontSize="13" VerticalAlignment="Center"/>
                            </Grid>
                        </Border>

                        <!-- Row 2: PC profile -->
                        <Border BorderBrush="#2A2522" BorderThickness="0,0,0,1" Padding="0,4" MinHeight="50">
                            <Grid>
                                <Grid.ColumnDefinitions>
                                    <ColumnDefinition Width="52"/>
                                    <ColumnDefinition Width="*"/>
                                    <ColumnDefinition Width="Auto"/>
                                </Grid.ColumnDefinitions>
                                <Border x:Name="Badge2" Grid.Column="0" Width="38" Height="38" CornerRadius="7" Background="#1C1917" VerticalAlignment="Center" HorizontalAlignment="Left" RenderTransformOrigin="0.5,0.5">
                                    <Border.RenderTransform><SkewTransform AngleX="-12"/></Border.RenderTransform>
                                    <TextBlock Text="&#x2713;" FontSize="16" FontWeight="Bold" Foreground="#4ADE80" HorizontalAlignment="Center" VerticalAlignment="Center" RenderTransformOrigin="0.5,0.5">
                                        <TextBlock.RenderTransform><SkewTransform AngleX="12"/></TextBlock.RenderTransform>
                                    </TextBlock>
                                </Border>
                                <StackPanel Grid.Column="1" VerticalAlignment="Center" Margin="10,0,10,0">
                                    <TextBlock x:Name="LblStep2" Text="PC profile" FontSize="15.5" FontWeight="SemiBold" Foreground="#F5F2EE"/>
                                    <TextBlock x:Name="ValStep2" Text="Auto" FontSize="13.5" Foreground="#A89F96" TextTrimming="CharacterEllipsis" Margin="0,2,0,0"/>
                                </StackPanel>
                                <Button x:Name="ActStep2" Grid.Column="2" Style="{StaticResource SmallBtn}" Content="PC Check" Height="32" Padding="14,0" FontSize="13" VerticalAlignment="Center"/>
                            </Grid>
                        </Border>

                        <!-- Row 3: Steady frame pacing -->
                        <Border BorderBrush="#2A2522" BorderThickness="0,0,0,1" Padding="0,4" MinHeight="50">
                            <Grid>
                                <Grid.ColumnDefinitions>
                                    <ColumnDefinition Width="52"/>
                                    <ColumnDefinition Width="*"/>
                                    <ColumnDefinition Width="Auto"/>
                                </Grid.ColumnDefinitions>
                                <Border x:Name="Badge3" Grid.Column="0" Width="38" Height="38" CornerRadius="7" Background="#1C1917" VerticalAlignment="Center" HorizontalAlignment="Left" RenderTransformOrigin="0.5,0.5">
                                    <Border.RenderTransform><SkewTransform AngleX="-12"/></Border.RenderTransform>
                                    <TextBlock Text="&#x2713;" FontSize="16" FontWeight="Bold" Foreground="#4ADE80" HorizontalAlignment="Center" VerticalAlignment="Center" RenderTransformOrigin="0.5,0.5">
                                        <TextBlock.RenderTransform><SkewTransform AngleX="12"/></TextBlock.RenderTransform>
                                    </TextBlock>
                                </Border>
                                <StackPanel Grid.Column="1" VerticalAlignment="Center" Margin="10,0,10,0">
                                    <TextBlock x:Name="LblStep3" Text="Frame pacing" FontSize="15.5" FontWeight="SemiBold" Foreground="#F5F2EE"/>
                                    <TextBlock x:Name="ValStep3" Text="Precise" FontSize="13.5" Foreground="#A89F96" TextTrimming="CharacterEllipsis" Margin="0,2,0,0"/>
                                </StackPanel>
                                <Button x:Name="ActStep3" Grid.Column="2" Style="{StaticResource SmallBtn}" Content="Tune" Height="32" Padding="14,0" FontSize="13" VerticalAlignment="Center"/>
                            </Grid>
                        </Border>

                        <!-- Row 4: Performance log -->
                        <Border BorderBrush="#2A2522" BorderThickness="0,0,0,1" Padding="0,4" MinHeight="50">
                            <Grid>
                                <Grid.ColumnDefinitions>
                                    <ColumnDefinition Width="52"/>
                                    <ColumnDefinition Width="*"/>
                                    <ColumnDefinition Width="Auto"/>
                                </Grid.ColumnDefinitions>
                                <Border x:Name="Badge4" Grid.Column="0" Width="38" Height="38" CornerRadius="7" Background="#1C1917" VerticalAlignment="Center" HorizontalAlignment="Left" RenderTransformOrigin="0.5,0.5">
                                    <Border.RenderTransform><SkewTransform AngleX="-12"/></Border.RenderTransform>
                                    <TextBlock Text="&#x2713;" FontSize="16" FontWeight="Bold" Foreground="#4ADE80" HorizontalAlignment="Center" VerticalAlignment="Center" RenderTransformOrigin="0.5,0.5">
                                        <TextBlock.RenderTransform><SkewTransform AngleX="12"/></TextBlock.RenderTransform>
                                    </TextBlock>
                                </Border>
                                <StackPanel Grid.Column="1" VerticalAlignment="Center" Margin="10,0,10,0">
                                    <TextBlock x:Name="LblStep4" Text="Perf log" FontSize="15.5" FontWeight="SemiBold" Foreground="#F5F2EE"/>
                                    <TextBlock x:Name="ValStep4" Text="Ready" FontSize="13.5" Foreground="#A89F96" TextTrimming="CharacterEllipsis" Margin="0,2,0,0"/>
                                </StackPanel>
                                <Button x:Name="ActStep4" Grid.Column="2" Style="{StaticResource SmallBtn}" Content="Analyze" Height="32" Padding="14,0" FontSize="13" VerticalAlignment="Center"/>
                            </Grid>
                        </Border>

                        <TextBlock x:Name="TxtKeyHints" Text="" FontSize="13" Foreground="#736A62" TextWrapping="Wrap" Margin="4,8,4,0"/>
                    </StackPanel>
                </StackPanel>
            </ScrollViewer>

            <!-- Docked action bar -->
            <Border Grid.Row="3" Background="#141210" BorderBrush="#2A2522" BorderThickness="0,1,0,0">
                <Grid Margin="26,12,20,12">
                    <Grid.ColumnDefinitions>
                        <ColumnDefinition Width="*"/>
                        <ColumnDefinition Width="Auto"/>
                    </Grid.ColumnDefinitions>
                    <StackPanel Grid.Column="0" VerticalAlignment="Center" Margin="0,0,16,0">
                        <TextBlock x:Name="TxtFootStatus" Text="Ready." FontSize="16" FontWeight="Bold" Foreground="#F5F2EE" TextTrimming="CharacterEllipsis"/>
                        <TextBlock x:Name="TxtFootSub" Text="" FontSize="13" Foreground="#A89F96" TextTrimming="CharacterEllipsis" Margin="0,2,0,0"/>
                        <TextBlock x:Name="TxtPlaySub" Text="" FontSize="12.5" Foreground="#736A62" TextTrimming="CharacterEllipsis" Margin="0,2,0,0"/>
                    </StackPanel>
                    <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center">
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
                                        <TextBlock Text="&#x25B6;" FontSize="13" Margin="0,2,12,0" VerticalAlignment="Center"/>
                                        <TextBlock x:Name="TxtPlayLabel" Text="PLAY" FontSize="22" FontWeight="Bold" FontStyle="Italic" VerticalAlignment="Center"/>
                                    </StackPanel>
                                </Button>
                                <Button x:Name="BtnPlayMore" Style="{StaticResource MoreBtn}" Content="&#x25BE;" FontSize="13" FontWeight="Bold" Margin="6,0,0,0"/>
                            </StackPanel>
                        </Grid>
                    </StackPanel>
                </Grid>
            </Border>

            <!-- Guided tour overlay -->
            <Grid x:Name="TourOverlay" Grid.RowSpan="4" Visibility="Collapsed" Background="#C4080605">
                <Canvas x:Name="TourCanvas" IsHitTestVisible="False">
                    <Border x:Name="TourRing" BorderBrush="#F97316" BorderThickness="2" CornerRadius="9" Background="#26F97316"/>
                </Canvas>
                <Border x:Name="TourCard" Width="400" HorizontalAlignment="Center" VerticalAlignment="Center"
                        Background="#141210" BorderBrush="#F97316" BorderThickness="1.5" CornerRadius="10" Padding="18,16">
                    <StackPanel>
                        <TextBlock x:Name="TourCounter" Text="1/5" FontSize="12" FontWeight="SemiBold" Foreground="#FDBA74" Margin="0,0,0,4"/>
                        <TextBlock x:Name="TourTitle" Text="Title" FontSize="17" FontWeight="Bold" Foreground="#F5F2EE" Margin="0,0,0,6"/>
                        <TextBlock x:Name="TourBody" Text="Body" FontSize="13.5" Foreground="#D8D1C9" TextWrapping="Wrap" LineHeight="21" Margin="0,0,0,14"/>
                        <Grid>
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="Auto"/>
                                <ColumnDefinition Width="Auto"/>
                            </Grid.ColumnDefinitions>
                            <Button x:Name="BtnTourSkip" Grid.Column="0" HorizontalAlignment="Left" Style="{StaticResource LinkTextBtn}" Foreground="#A89F96" FontSize="13" FontWeight="SemiBold" Content="Skip tour"/>
                            <Button x:Name="BtnTourBack" Grid.Column="1" Style="{StaticResource SmallBtn}" Content="Back" Height="34" Padding="16,0" Margin="0,0,8,0"/>
                            <Button x:Name="BtnTourNext" Grid.Column="2" Style="{StaticResource SmallBtn}" Background="#F97316" Foreground="#170A02" Content="Next" Height="34" Padding="18,0"/>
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
    $badgePath = if (Test-Path -LiteralPath $pngFile) { $pngFile } elseif (Test-Path -LiteralPath $icoFile) { $icoFile } else { $null }
    if ($badgePath) {
        try {
            $bmpBadge = New-Object System.Windows.Media.Imaging.BitmapImage
            $bmpBadge.BeginInit(); $bmpBadge.UriSource = New-Object System.Uri($badgePath); $bmpBadge.CacheOption = 'OnLoad'; $bmpBadge.EndInit()
            $elBrandIcon.Source = $bmpBadge
        } catch { }
    }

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
    $brBlue     = New-WpfBrush '#F97316'
    $brBlueHi   = New-WpfBrush '#FDBA74'
    $brCtrl     = New-WpfBrush '#1C1917'
    $brCtrlHi   = New-WpfBrush '#26221F'
    $brFg       = New-WpfBrush '#F5F2EE'
    $brMuted    = New-WpfBrush '#A89F96'
    $brSubtle   = New-WpfBrush '#736A62'
    $brLightBlu = New-WpfBrush '#FDBA74'
    $brOk       = New-WpfBrush '#4ADE80'
    $brWarn     = New-WpfBrush '#FBBF24'
    $brBad      = New-WpfBrush '#F87171'
    $brAccentFg = New-WpfBrush '#170A02'
    $brSlab     = New-WpfSlabBrush '#FB923C' '#F97316'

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
        if ($selected) {
            $ent.Card.Background = $brSlab
            $ent.Title.Foreground = $brAccentFg
            if ($ent.Pill) { $ent.Pill.Background = $brAccentFg; $ent.PillText.Foreground = $brBlueHi }
        } elseif ($hover) {
            $ent.Card.Background = $brCtrlHi
            $ent.Title.Foreground = $brFg
            if ($ent.Pill) { $ent.Pill.Background = $brBlue; $ent.PillText.Foreground = $brAccentFg }
        } else {
            $ent.Card.Background = $brCtrl
            $ent.Title.Foreground = $brFg
            if ($ent.Pill) { $ent.Pill.Background = $brBlue; $ent.PillText.Foreground = $brAccentFg }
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
        $elTourCard.Margin = if ($stepInfo.CardPos -eq 'Top') { New-Object System.Windows.Thickness(0, 104, 0, 0) } else { New-Object System.Windows.Thickness(0, 0, 0, 104) }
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
        $elBtnNavPlay.Content = ([string](T 'ui.nav_play')).ToUpperInvariant()
        $elBtnNavAdv.Content  = ([string](T 'ui.nav_adv')).ToUpperInvariant()
        $elBtnNavPc.Content   = ([string](T 'ui.nav_pc')).ToUpperInvariant()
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

                $slab = New-Object System.Windows.Controls.Border
                $slab.CornerRadius = New-Object System.Windows.CornerRadius(7)
                $slab.Background = $brCtrl
                $slab.MinHeight = 52
                $slab.Cursor = if ($nGrp -eq 1) { [System.Windows.Input.Cursors]::Arrow } else { [System.Windows.Input.Cursors]::Hand }
                $slab.Tag = $grp.Exp
                $slab.Margin = New-Object System.Windows.Thickness(6, 0, 10, 0)
                $slab.RenderTransformOrigin = New-Object System.Windows.Point(0.5, 0.5)
                $slab.RenderTransform = New-Object System.Windows.Media.SkewTransform(-12, 0)

                $inner = New-Object System.Windows.Controls.Border
                $inner.Padding = New-Object System.Windows.Thickness(22, 8, 22, 8)
                $inner.RenderTransformOrigin = New-Object System.Windows.Point(0.5, 0.5)
                $inner.RenderTransform = New-Object System.Windows.Media.SkewTransform(12, 0)

                $rowG = New-Object System.Windows.Controls.Grid
                $c0 = New-Object System.Windows.Controls.ColumnDefinition
                $c0.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
                $c1 = New-Object System.Windows.Controls.ColumnDefinition
                $c1.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Auto)
                [void]$rowG.ColumnDefinitions.Add($c0)
                [void]$rowG.ColumnDefinitions.Add($c1)

                $tTitle = New-Object System.Windows.Controls.TextBlock
                $tTitle.Text = T $grp.Title
                $tTitle.FontSize = 19; $tTitle.FontWeight = 'Bold'; $tTitle.FontStyle = 'Italic'
                $tTitle.Foreground = $brFg
                $tTitle.VerticalAlignment = 'Center'
                $tTitle.TextTrimming = 'CharacterEllipsis'
                [System.Windows.Controls.Grid]::SetColumn($tTitle, 0)
                [void]$rowG.Children.Add($tTitle)

                $recPill = $null; $recTxt = $null
                if ($isRec) {
                    $recPill = New-Object System.Windows.Controls.Border
                    $recPill.Background = $brBlue
                    $recPill.CornerRadius = New-Object System.Windows.CornerRadius(999)
                    $recPill.Padding = New-Object System.Windows.Thickness(8, 1, 8, 2)
                    $recPill.VerticalAlignment = 'Center'
                    $recPill.Margin = New-Object System.Windows.Thickness(8, 0, 0, 0)
                    $recTxt = New-Object System.Windows.Controls.TextBlock
                    $recTxt.Text = T 'ui.exp_rec_badge'
                    $recTxt.FontSize = 10.5; $recTxt.FontWeight = 'Bold'; $recTxt.Foreground = $brAccentFg
                    $recPill.Child = $recTxt
                    [System.Windows.Controls.Grid]::SetColumn($recPill, 1)
                    [void]$rowG.Children.Add($recPill)
                }
                $inner.Child = $rowG
                $slab.Child = $inner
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
    $elBtnNavAdv.Add_Click({ & $openAdvAct })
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
    [void]$win.ShowDialog()
    Save-Ini $cfg
    return $script:launch
}
