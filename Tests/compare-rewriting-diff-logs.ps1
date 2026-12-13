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
    "net11.0|testing" = "A8CC1E2B32A839A3DCF3960DA92D06D3ADBD238D323449DB5D28E25FBCC07077"
    "net11.0|actors" = "E0E2AC1321EF6AD6E3FDBA8186668F27E9580388D902DECA4ECB0869CAE221D3"
    "net11.0|actors-testing" = "835D062BFADB1353EC1466564C94DAE133001263AC91931AB6F4C473CB206986"
    "net10.0|rewriting" = "F11644AB2D50AE0029D5AB546B8202B034D61CCC686E49ACBCB622749352522D"
    "net10.0|rewriting-helpers" = "6C25B8F64593309BD37E258A2C59683FB56B63B281AA20A9B41015D2BFDD2D85"
    "net10.0|testing" = "A8CC1E2B32A839A3DCF3960DA92D06D3ADBD238D323449DB5D28E25FBCC07077"
    "net10.0|actors" = "E0E2AC1321EF6AD6E3FDBA8186668F27E9580388D902DECA4ECB0869CAE221D3"
    "net10.0|actors-testing" = "835D062BFADB1353EC1466564C94DAE133001263AC91931AB6F4C473CB206986"
    "net8.0|rewriting" = "39960084CE1C3E6D6AE0F4A738CDAACDA367E9433B295BADED3D95C07068ECFD"
    "net8.0|rewriting-helpers" = "6C25B8F64593309BD37E258A2C59683FB56B63B281AA20A9B41015D2BFDD2D85"
    "net8.0|testing" = "2DCDA8C8217CF414500D60F6244B2D433DD601A41DAA97B50B5B6EC98219FA21"
    "net8.0|actors" = "468473FDFFF5D2B9E75CAB2B184C0652E0C7360B790E7175D1CF75A2E6ADE1C1"
    "net8.0|actors-testing" = "96F4EF03C9FC3DB2E510B2D9A6324DA530D0869584D9CBDD166DED2CDA9D72C7"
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
