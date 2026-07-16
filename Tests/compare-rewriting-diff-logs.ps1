# Copyright (c) Microsoft Corporation.
# Licensed under the MIT License.

param(
    [ValidateSet("net11.0", "net10.0", "net8.0")]
    [string]$framework = "net11.0"
)

Import-Module $PSScriptRoot/../Scripts/common.psm1 -Force

$targets = [ordered]@{
    "rewriting" = "Tests.Rewriting"
    "rewriting-helpers" = "Tests.Rewriting.Helpers"
    "testing" = "Tests.BugFinding"
    "actors" = "Tests.Actors"
    "actors-testing" = "Tests.Actors.BugFinding"
}

$expected_hashes = [ordered]@{
    "net11.0|rewriting" = "6E2007643412BE42343826DC1E122E73484BD40D469F25FF1C87014BA59DCB96"
    "net11.0|rewriting-helpers" = "6C25B8F64593309BD37E258A2C59683FB56B63B281AA20A9B41015D2BFDD2D85"
    "net11.0|testing" = "F880099A45651915C5FF16932AB24047985CA447AB3B46EBE17654E00C2C521A"
    "net11.0|actors" = "4327F9BCD17301A227BE5359F89A18205A9B307A97BF0B9D3265F3942D21A068"
    "net11.0|actors-testing" = "ACB8AACFFB6F5C9A24A88B1E9A27442792B6583C87D2D920D1CC22F177466716"
    "net10.0|rewriting" = "6E2007643412BE42343826DC1E122E73484BD40D469F25FF1C87014BA59DCB96"
    "net10.0|rewriting-helpers" = "6C25B8F64593309BD37E258A2C59683FB56B63B281AA20A9B41015D2BFDD2D85"
    "net10.0|testing" = "F880099A45651915C5FF16932AB24047985CA447AB3B46EBE17654E00C2C521A"
    "net10.0|actors" = "4327F9BCD17301A227BE5359F89A18205A9B307A97BF0B9D3265F3942D21A068"
    "net10.0|actors-testing" = "ACB8AACFFB6F5C9A24A88B1E9A27442792B6583C87D2D920D1CC22F177466716"
    "net8.0|rewriting" = "480DDD93DE384BD0C7232D80058525BD3E974557FC5A9D9DBE09CEF49D2017D8"
    "net8.0|rewriting-helpers" = "6C25B8F64593309BD37E258A2C59683FB56B63B281AA20A9B41015D2BFDD2D85"
    "net8.0|testing" = "BAE856902B29B22F802A40F29882763787A7185DEB57124EF68900D7520D6ABF"
    "net8.0|actors" = "0E0199686E71F8DD84CCEA3EADBD4BA024A522A4103CA432629D3F2EDA50D8BB"
    "net8.0|actors-testing" = "A76F1ABB5612008DB4502EF90DA7C4B91674AE1991D77EE4E28DE8726D759157"
}

Write-Comment -prefix "." -text "Comparing the test rewriting diff logs" -color "yellow"

# Compare all IL diff logs.
$succeeded = $true
foreach ($kvp in $targets.GetEnumerator()) {
    $project = $($kvp.Value)
    if ($project -eq $targets["actors"]) {
        $project = $targets["actors-testing"]
    } elseif ($project -eq $targets["rewriting-helpers"]) {
        $project = $targets["rewriting"]
    }

    $new = "$PSScriptRoot/$project/bin/$framework/Microsoft.Coyote.$($kvp.Value).diff.json"
    $new_hash = $(Get-FileHash $new).Hash
    Write-Comment -prefix "..." -text "Computed IL diff hash '$new_hash' for '$($kvp.Value)' project"
    $expected_hash = $expected_hashes["$framework|$($kvp.Key)"]
    if ($new_hash -ne $expected_hash) {
        Write-Error "The '$($kvp.Value)' project's IL diff hash '$new_hash' is not the expected '$expected_hash'."
        $succeeded = $false
    }
}

if (-not $succeeded) {
    exit 1
}

Write-Comment -prefix "." -text "Done" -color "green"
