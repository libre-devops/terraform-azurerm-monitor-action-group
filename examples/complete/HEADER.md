<!--
  Header for the complete example README. Edit this file, then run `just docs`
  (or ./Sort-LdoTerraform.ps1 -IncludeExamples) to regenerate the section between the markers.
  The example's main.tf is embedded into the README automatically (see .terraform-docs.yml).
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="200">
    </picture>
  </a>
</div>

# Complete example

The appliable receiver surface: a paging group fanning out to email (including one legacy-schema
opt-out, which the check surfaces), a webhook, the Monitoring Reader ARM role, and the Azure
mobile app, plus a second group showing enabled = false
(silenced without unwiring). The paging group opts in to a system-assigned managed identity,
which the module writes through azapi. The action group's managed identity is a preview feature
of Azure Monitor, so the write uses a preview api-version, `2024-10-01-preview` by default.
Receivers needing live backing resources (event hub, function, logic app, runbook, ITSM), the
receivers that call those as an identity, and phone receivers (Azure validates against real
numbering plans) are covered by the mocked tests. The environment comes from the Terraform
workspace (`terraform.workspace`), not a variable. Run it with `just e2e complete`, which applies
the stack then always destroys it.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)
