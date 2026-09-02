# Copyright (c) Microsoft Corporation.
# Licensed under the MIT License.

function CheckPSVersion() {
     $ver = $PSVersionTable["PSVersion"]
     if ($ver -lt [version]"7.0.0") {
         Write-Error "Please use latest version of 'pwsh' to run this script"
         Write-Error "You can install it using: dotnet tool install -f powershell" 
         Exit 1
     }
}

# Invokes the specified coyote tool command on the specified target.
function Invoke-CoyoteTool([String]$cmd, [String]$dotnet, [String]$framework, [String]$target, [String]$key) {
    Write-Comment -prefix "..." -text "Rewriting '$target' ($framework)"

    $tool = Join-Path -Path "." -ChildPath "bin" -AdditionalChildPath @($framework, "coyote.exe")
    $command = "$cmd $target"

    if (-not (Test-Path $tool)) {
        $tool = $dotnet
        $coyote = Join-Path -Path "." -ChildPath "bin" -AdditionalChildPath @($framework, "coyote.dll")
        $command = "$coyote $cmd $target"
    }

    if ($cmd -eq "rewrite" -and $framework -eq "net462" -and $IsWindows) {
        # NOTE: Mono.Cecil cannot sign assemblies on unix platforms.
        $command = "$command -snk $key"
    }

    Write-Comment -prefix "..." -text "$tool"
    $error_msg = "Failed to $cmd '$target'"
    Invoke-ToolCommand -tool $tool -cmd $command -error_msg $error_msg
}

# Builds the specified .NET project
function Invoke-DotnetBuild([String]$dotnet, [String]$solution, [String]$config, [bool]$local, [bool]$nuget) {
    Write-Comment -prefix "..." -text "Building $solution"

    $platform = "/p:Platform=`"Any CPU`""
    $restore_command = "restore $solution"
    $build_command = "build -c $config $solution --no-restore"
    if ($local -and $nuget) {
        $nuget_config_file = "$PSScriptRoot/../NuGet.config"
        $restore_command = "$restore_command --configfile $nuget_config_file /p:UseLocalNugetPackages=true $platform"
        $build_command = "$build_command /p:UseLocalNugetPackages=true $platform"
    } elseif ($local) {
        $nuget_config_file = "$PSScriptRoot/../Samples/NuGet.config"
        $restore_command = "$restore_command --configfile $nuget_config_file /p:UseLocalCoyote=true $platform"
        $build_command = "$build_command /p:UseLocalCoyote=true $platform"
    }

    Invoke-ToolCommand -tool $dotnet -cmd $restore_command -error_msg "Failed to restore $solution"
    Invoke-ToolCommand -tool $dotnet -cmd $build_command -error_msg "Failed to build $solution"
}

# Runs the specified .NET test using the specified framework.
function Invoke-DotnetTest([String]$dotnet, [String]$project, [String]$target, [string]$filter, [string]$framework, [string]$logger, [string]$verbosity) {
    Write-Comment -prefix "..." -text "Testing '$project' ($framework)"
    if (-not (Test-Path $target)) {
        Write-Error "tests for '$project' ($framework) not found."
        exit
    }

    $command = "test $target -f $framework --no-build -v $verbosity --logger 'trx' --blame --blame-crash"
    if ($framework -eq "net8.0") {
        # The secondary .NET target only exists in 'TargetFrameworks' when
        # BUILD_NET8 is set (see Common/build.props), so it must also be set
        # when evaluating the project for 'dotnet test', otherwise the run
        # silently executes zero tests.
        $command = "$command /p:BUILD_NET8=yes"
    } elseif ($framework -eq "net472") {
        # Same for the .NET Framework target of the test projects, which rides
        # the BUILD_NET462 opt-in (see Common/build.props).
        $command = "$command /p:BUILD_NET462=yes"
    }

    if (!($filter -eq "")) {
        $command = "$command --filter $filter"
    }

    if (!($logger -eq "")) {
        $command = "$command --logger $logger"
    }

    $start_time = Get-Date
    $error_msg = "Failed to test '$project'"

    # Do not exit on failure yet: first parse the results file so a failing
    # run also reports which tests failed (the interesting detail is often
    # megabytes above the end of the CI log otherwise).
    Write-Host "Invoking $dotnet $command"
    Invoke-Expression "$dotnet $command"
    $test_exit_code = $LASTEXITCODE

    # The 'trx' logger above writes a results file into the project's
    # TestResults directory. If this run produced no new results file then no
    # tests were executed, which must fail loudly: 'dotnet test --no-build'
    # exits successfully without running any tests when the restored NuGet
    # packages backing the project are missing.
    $results_dir = Join-Path -Path (Split-Path -Path $target -Parent) -ChildPath "TestResults"
    $results = Get-ChildItem -Path "$results_dir/*.trx" -ErrorAction SilentlyContinue | `
        Where-Object LastWriteTime -ge $start_time
    if ($null -eq $results) {
        Write-Error "No test results found for '$project' ($framework); 'dotnet test' did not execute any tests."
        exit 1
    }

    $elapsed = (Get-Date) - $start_time
    $elapsed_text = if ($elapsed.TotalMinutes -ge 1) { "{0:N1} min" -f $elapsed.TotalMinutes } else { "{0:N0} s" -f $elapsed.TotalSeconds }
    $trx = $results | Sort-Object LastWriteTime | Select-Object -Last 1
    $counters = Get-TestResultCounters -path $trx.FullName
    if ($null -eq $counters) {
        Write-Comment -prefix "....." -text "Unable to parse the test counters from '$($trx.Name)'." -color "yellow"
    } else {
        Write-Comment -prefix "....." -text "Executed $($counters.executed) tests in ${elapsed_text}: $($counters.passed) passed, $($counters.failed) failed" -color "green"
        foreach ($failed_test in $counters.failedTests) {
            Write-Comment -prefix "....." -text "Failed: $failed_test" -color "red"
        }

        # Report the slowest tests so a slow CI leg can be attributed without
        # digging through the (very verbose) test log.
        foreach ($slow_test in $counters.slowestTests) {
            Write-Comment -prefix "....." -text ("Slowest: {0:N1}s {1}" -f $slow_test.Seconds, $slow_test.Name)
        }

        if ($env:GITHUB_STEP_SUMMARY) {
            "| $project | $framework | $($counters.total) | $($counters.passed) | $($counters.failed) | $($counters.notExecuted) | $elapsed_text |" | `
                Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Encoding utf8 -Append
            foreach ($failed_test in $counters.failedTests) {
                "| ``$failed_test`` | $framework | failed | | | | |" | `
                    Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Encoding utf8 -Append
            }

            foreach ($slow_test in $counters.slowestTests) {
                ("| &nbsp;&nbsp;slowest: ``{0}`` | {1} | | | | | {2:N1} s |" -f $slow_test.Name, $framework, $slow_test.Seconds) | `
                    Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Encoding utf8 -Append
            }
        }
    }

    if (-not ($test_exit_code -eq 0)) {
        Write-Error $error_msg
        exit $test_exit_code
    }
}

# Extracts the result counters from the specified TRX results file. The file is
# streamed with an XmlReader because TRX files embed the captured test output
# and can grow far beyond the document size limits of the '[xml]' cast.
function Get-TestResultCounters([String]$path) {
    $counters = $null
    $failed_tests = @()
    $durations = [System.Collections.Generic.List[object]]::new()
    try {
        $reader = [System.Xml.XmlReader]::Create($path)
        try {
            while ($reader.Read()) {
                if ($reader.NodeType -ne [System.Xml.XmlNodeType]::Element) {
                    continue
                }

                if ($reader.LocalName -eq "UnitTestResult") {
                    # The result elements precede the summary, so collect the
                    # failed test names and the durations in the same
                    # forward-only pass.
                    $test_name = $reader.GetAttribute("testName")
                    if ($reader.GetAttribute("outcome") -eq "Failed") {
                        $failed_tests += $test_name
                    }

                    $duration = $reader.GetAttribute("duration")
                    if ($duration) {
                        $seconds = [TimeSpan]::Parse($duration, [System.Globalization.CultureInfo]::InvariantCulture).TotalSeconds
                        $short_name = $test_name -replace '^Microsoft\.Coyote\.', ''
                        $durations.Add([pscustomobject]@{ Name = $short_name; Seconds = $seconds })
                    }
                } elseif ($reader.LocalName -eq "Counters") {
                    $counters = @{
                        total = $reader.GetAttribute("total")
                        executed = $reader.GetAttribute("executed")
                        passed = $reader.GetAttribute("passed")
                        failed = $reader.GetAttribute("failed")
                        notExecuted = $reader.GetAttribute("notExecuted")
                        failedTests = $failed_tests
                        slowestTests = @($durations | Sort-Object Seconds -Descending | Select-Object -First 5)
                    }
                    break
                }
            }
        } finally {
            $reader.Dispose()
        }
    } catch {
        $counters = $null
    }

    return $counters
}

# Runs the specified tool command.
function Invoke-ToolCommand([String]$tool, [String]$cmd, [String]$error_msg) {
    Write-Host "Invoking $tool $cmd"
    Invoke-Expression "$tool $cmd"
    if (-not ($LASTEXITCODE -eq 0)) {
        Write-Error $error_msg
        exit $LASTEXITCODE
    }
}

function FindProgram([String]$name) {
    $result = $null
    $path = $ENV:PATH.split([System.IO.Path]::PathSeparator) | ForEach-Object {
        $test = Join-Path -Path $_ -ChildPath $name
        if ($IsWindows) {
            $test = $test + ".exe"
        }
        if (Test-Path -Path $test) {
            $result = $test
        }
    }
    return $result
}

function GetAssemblyName([String]$path){
    $AssemblyName = $null;
    $doc = [System.Xml.Linq.XDocument]::Load($path);
    $name = [System.Xml.Linq.XName]::Get("AssemblyName", $r.Name.Namespace);
    $doc.Root.Descendants($name) | ForEach-Object { $AssemblyName = $_.Value };
    return $AssemblyName
}

# Finds the path of the .NET SDK.
function FindDotNetSdkPath([String]$dotnet) {
    $dotnet_sdks = Invoke-Expression "$dotnet --list-sdks"
    $dotnet_sdk_path = $dotnet_sdks | ForEach-Object {
        $sdk_path = ($_ -split {$_ -eq '[' -or $_ -eq ']'})[1]
        return $sdk_path
    }

    if ($dotnet_sdk_path -is [array]) {
        $dotnet_sdk_path = $dotnet_sdk_path[0]
    }

    return $dotnet_sdk_path
}

# Finds the path of the .NET runtime.
function FindDotNetRuntimePath([String]$dotnet, [String]$runtime) {
    $dotnet_runtimes = Invoke-Expression "$dotnet --list-runtimes"
    $dotnet_runtime_path = $dotnet_runtimes | ForEach-Object {
        $runtime_path = ($_ -split {$_ -eq '[' -or $_ -eq ']'})[1]
        if ($runtime_path.Contains($runtime)) {
            return $runtime_path
        }
    }

    if ($dotnet_runtime_path -is [array]) {
        $dotnet_runtime_path = $dotnet_runtime_path[0]
    }

    return $dotnet_runtime_path
}

# Finds the dotnet SDK version.
function FindDotNetSdkVersion([String]$dotnet_sdk_path) {
    $globalJson = Join-Path -Path $PSScriptRoot -ChildPath ".." -AdditionalChildPath @("global.json")
    $json = Get-Content $globalJson | Out-String | ConvertFrom-Json
    $global_version = $json.sdk.version
    Write-Comment -prefix "..." -text "Searching for .NET SDK version '$global_version' in '$dotnet_sdk_path'"
    $matching_version = FindMatchingVersion -path $dotnet_sdk_path -version $global_version
    if ($null -ne $matching_version) {
        if ($global_version -eq $matching_version) {
            Write-Comment -prefix "....." -text "Found expected .NET SDK version '$matching_version'"
        }
    }

    return $matching_version
}

# Finds the dotnet runtime version.
function FindDotNetRuntimeVersion([String]$dotnet_runtime_path) {
    $globalJson = Join-Path -Path $PSScriptRoot -ChildPath ".." -AdditionalChildPath @("global.json")
    $json = Get-Content $globalJson | Out-String | ConvertFrom-Json
    $global_version = $json.sdk.version
    return FindMatchingVersion -path $dotnet_runtime_path -version $global_version
}

# Searches the specified directory for the closest match for the given version.
function FindMatchingVersion([String]$path, [version]$version) {
    $matching_version = $null
    $best_match = $null
    $exact_match = $false
    if ("" -ne $path) {
        foreach ($item in Get-ChildItem $path  -directory) {
            $name = $item.Name
            $global_version = $name
            if ($name.Contains("-preview")) {
                # For the string to be legal in global.json it must
                # be major.minor.patch or major.minor.patch-preview.
                # So we have to remove any preview version like you see
                # in "5.0.100-preview.7.20366.6"
                $name = $name.Split("-preview")[0]
                $global_version = "$name-preview"
            }

            try {
              $v = [version] $name
              if ($v.Major -eq $version.Major -and $v.Minor -eq $version.Minor ) {
                if ($null -eq $best_match) {
                    $best_match = $v
                    $matching_version = $global_version
                }
                elseif ($v.Build -eq $version.Build) {
                    $exact_match = $true
                    $best_match = $v
                    $matching_version = $global_version
                }
                elseif ($v -gt $best_match -and $exact_match -eq $false) {
                    # Use the newest version then.
                    $best_match = $v
                    $matching_version = $global_version
                }
              }
            } catch {
               # Ignore 'NuGetFallbackFolder' and other none version numbered folders.
            }
        }

        return [string] $matching_version
    }
}

function Write-Comment([String]$prefix, [String]$text, [String]$color = "white") {
    if ($prefix.Length -gt 0) {
        $prefix = "$prefix "
    }

    Write-Host $prefix -b "black" -nonewline; Write-Host $text -b "black" -f $color
}

function Write-Error([String]$text) {
    Write-Host "Error: $text" -b "black" -f "red"
}
