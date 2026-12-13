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
    "net11.0|rewriting" = "F11644AB2D50AE0029D5AB546B8202B034D61CCC686E49ACBCB622749352522D"
    "net11.0|rewriting-helpers" = "6C25B8F64593309BD37E258A2C59683FB56B63B281AA20A9B41015D2BFDD2D85"
    "net11.0|testing" = "5D69BC34C4F9210F5565F9A9B45C5792FEDD0A8659EC31B4E057698A04FCD92C"
    "net11.0|actors" = "C5B63BA2FA5BDCC7923EC2B03B0AF7289E9A413562236531C7C8CE23A9B71ED3"
    "net11.0|actors-testing" = "2C93943193EF65F072F232201BD9A8CDF7B9AD5C5B5DE992CE923ED644BDD3EF"
    "net10.0|rewriting" = "F11644AB2D50AE0029D5AB546B8202B034D61CCC686E49ACBCB622749352522D"
    "net10.0|rewriting-helpers" = "6C25B8F64593309BD37E258A2C59683FB56B63B281AA20A9B41015D2BFDD2D85"
    "net10.0|testing" = "5D69BC34C4F9210F5565F9A9B45C5792FEDD0A8659EC31B4E057698A04FCD92C"
    "net10.0|actors" = "C5B63BA2FA5BDCC7923EC2B03B0AF7289E9A413562236531C7C8CE23A9B71ED3"
    "net10.0|actors-testing" = "2C93943193EF65F072F232201BD9A8CDF7B9AD5C5B5DE992CE923ED644BDD3EF"
    "net8.0|rewriting" = "39960084CE1C3E6D6AE0F4A738CDAACDA367E9433B295BADED3D95C07068ECFD"
    "net8.0|rewriting-helpers" = "6C25B8F64593309BD37E258A2C59683FB56B63B281AA20A9B41015D2BFDD2D85"
    "net8.0|testing" = "A9C07F89A308390783AD755A83B9695FF94A3E9D052D519799E6A20DB1D0E8CB"
    "net8.0|actors" = "91A86469E8B3BB5A95B7131A5E2C21466F3138E3CFD1EB19B03443D248BD8F31"
    "net8.0|actors-testing" = "6B5334C455A044C41BA8A38D80C470E55447A4ADD0668E5C884139AEEF251BBA"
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
