## Étape 0 — Préparation — 2026-12-04
- Statut : terminée côté code ; vérifications de console à cocher (voir ci-dessous)
- Fait :
  - compte : utilisateur IAM `sara-admin` (AdministratorAccess, MFA, aucune clé d'accès) ;
    MFA root déjà actif ; budget `reviewguard-budget` (1 $/mois, alerte à 80 %, e-mail vérifié)
  - dépôt GitHub public `ALAOUISOSSISARA/reviewguard`, `.gitignore` poussé en premier
  - bootstrap/ appliqué en local (état local ignoré par Git) :
    providers.tf, state_bucket.tf, oidc.tf, boundary.tf, roles.tf
  - ressources AWS créées : bucket d'état (versionné, chiffré SSE-S3, accès public bloqué,
    refus du HTTP), fournisseur OIDC GitHub, politique `reviewguard-boundary`,
    rôles `reviewguard-gha-plan` et `reviewguard-gha-apply`
  - infra/providers.tf et infra/variables.tf ; `terraform init` réussi avec le backend S3
- Vérifications passées :
  - `get-bucket-versioning` = Enabled ; `get-public-access-block` = 4 × true
  - `git check-ignore` confirme que `*.tfstate` est ignoré
  - `terraform validate` OK dans bootstrap/ et infra/
  - `terraform -chdir=infra init` : backend "s3" configuré
- Écarts par rapport au plan :
  - authentification locale par `aws login` (session temporaire, expire) au lieu de CloudShell
  - Terraform 1.17.2, AWS CLI 2.42.7, fournisseur aws 6.74.0 (bootstrap) puis 6.75.0 (infra)
  - l'écran de création d'utilisateur IAM ne propose plus le choix « Identity Center »
  - roles.tf découpé en deux commits (D1 plan, D2 apply)
  - droits des services (DynamoDB, Lambda, API Gateway...) volontairement NON ajoutés aux rôles
- Problèmes rencontrés et solutions :
  - session `aws login` expirée au premier `plan` : relancer `aws login`
  - roles.tf pollué par du texte de terminal collé : `git checkout -- bootstrap/roles.tf`,
    puis collage du seul bloc HCL
  - commandes lancées depuis la racine du dépôt au lieu de bootstrap/ : `validate` ne prouve rien
    sans fichiers `.tf`, toujours vérifier le prompt
- Reste à faire :
  - vérifier dans la console les `sub` des deux rôles
  - ajouter aux rôles plan/apply les droits des services (étape 2)
  - resserrer `iam:AttachRolePolicy` (étape 2)
  - activités « Explorer AWS » (budget fait ; Lambda et terrain de jeu Bedrock restent)