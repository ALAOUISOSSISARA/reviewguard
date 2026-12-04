# ReviewGuard — Bilan de l'étape 0 (Préparation)

Date : 4 décembre 2026
Région de travail : `us-east-1`
Plan AWS : gratuit, jamais passé au payant, fin le 8 janvier 2027

> L'identifiant du compte est remplacé par `<ID_COMPTE>` dans ce fichier, car `docs/` est dans un dépôt public. Dans le code, la valeur réelle apparaît (ARN, nom du bucket) : ce n'est pas un secret, mais on ne le met pas en avant.

---

## 1. Entrée à ajouter à `docs/JOURNAL.md`

```markdown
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
```

---

## 2. Description complète de ce qui a été fait

### 2.1 Objectif de l'étape

Poser les fondations dont tout le reste dépend : un compte protégé, une surveillance des coûts, un dépôt, un endroit sûr pour stocker l'état Terraform, et deux identités que GitHub Actions pourra endosser sans aucune clé stockée.

### 2.2 Le compte (tâche 0.1)

| Élément | Ce qui a été fait | Pourquoi |
|---|---|---|
| Utilisateur IAM `sara-admin` | Créé avec accès console, mot de passe changé à la première connexion, `AdministratorAccess` | Root ne peut pas être restreint ni révoqué ; un utilisateur IAM oui, et ses actions sont attribuées nominativement dans CloudTrail |
| MFA | Application d'authentification (TOTP) sur `sara-admin` ; root l'avait déjà | Un mot de passe volé ne suffit plus |
| Clés d'accès | Aucune | Règle 2.3.2 : pas de clé permanente |
| Budget | `reviewguard-budget`, 1 $ mensuel, alerte à 80 % du coût réel, e-mail vérifié | Signal d'usage anormal ; l'alerte ne bloque rien |

Point à retenir : depuis septembre 2026, AWS n'envoie les alertes de budget qu'aux adresses vérifiées. Tant que la vérification est « Pending », le budget ne protège de rien.

### 2.3 Le dépôt (tâche 0.2)

- Dépôt public `reviewguard`, car les minutes GitHub Actions sont illimitées.
- `.gitignore` poussé **avant** tout autre fichier : `.terraform/`, `*.tfstate`, `*.tfstate.*`, `*.tfplan`, `.env`, `__pycache__/`, `build/`.
- Principe : dans un dépôt public, tout l'historique est lisible, et un secret supprimé reste récupérable. On évite donc d'y mettre quoi que ce soit de sensible dès le départ.
- Commits faits un fichier à la fois (`git add <fichier>`), avec `git status` avant chaque commit.

### 2.4 Les outils locaux

- Terraform 1.17.2 (minimum requis : 1.10, pour `use_lockfile`).
- AWS CLI 2.42.7 (v2).
- Authentification par `aws login` : ouvre le navigateur, connexion `sara-admin` + MFA, session temporaire stockée localement. La session expire : en cas d'erreur « login session has expired », relancer `aws login --region us-east-1`.
- Distinction importante : `aws login` n'est pas de l'OIDC. Dans les deux cas les identifiants sont temporaires (STS), mais OIDC fait intervenir un fournisseur d'identité externe (GitHub) qui signe un jeton ; `aws login` authentifie un humain connu d'AWS.
- J'ai refusé (`n`) l'installation de « AWS skills / serveur MCP » pour agents IA : hors plan, et un agent avec les droits d'`AdministratorAccess` pourrait créer des ressources facturées sans relecture.

### 2.5 `bootstrap/` : le problème de l'œuf et de la poule

Terraform stocke son état dans S3, mais quelque chose doit créer ce bucket. Solution : `bootstrap/` n'a **pas de backend** ; son état reste dans un fichier local (`bootstrap/terraform.tfstate`), ignoré par Git. Ce fichier est la seule trace des ressources de `bootstrap/` : à conserver, ne jamais pousser.

Fichiers et rôle de chacun :

| Fichier | Contenu | Ressources créées |
|---|---|---|
| `providers.tf` | Version de Terraform, fournisseur AWS `~> 6.0`, `default_tags` (Project, Owner, ManagedBy) | 0 |
| `state_bucket.tf` | Bucket `reviewguard-tfstate-<ID_COMPTE>` | 5 |
| `oidc.tf` | Fournisseur OIDC `token.actions.githubusercontent.com`, audience `sts.amazonaws.com` | 1 |
| `boundary.tf` | Politique de limite de permissions `reviewguard-boundary` | 1 |
| `roles.tf` | Rôles `reviewguard-gha-plan` et `reviewguard-gha-apply` avec leurs politiques | 4 |

Total : 11 ressources, toutes dans l'ordre prédit avant chaque `plan`.

#### Le bucket d'état (5 ressources)

- Versionnement : on peut restaurer un état écrasé ou supprimé (via `list-object-versions` puis `copy-object`). Il ne protège pas contre la suppression du bucket lui-même.
- Chiffrement SSE-S3 (clé gérée par AWS, gratuite ; pas de KMS client, règle 2.4).
- Blocage de tout accès public (les quatre options à `true`).
- Politique qui refuse toute requête non HTTPS (`aws:SecureTransport = false`). C'est un `Deny`, donc il ne donne aucun droit.
- `force_destroy = false` : Terraform refuse de supprimer un bucket non vide ; à la clôture il faudra le vider, versions comprises.

#### Le fournisseur OIDC (1 ressource)

Déclare à AWS que les jetons signés par GitHub sont vérifiables. Il ne donne **aucun droit** : ce sont les rôles qui décident. Aucune empreinte (thumbprint) à fournir avec le fournisseur AWS 6.x.

#### La limite de permissions (1 ressource)

Un plafond : les droits réels d'un rôle sont l'**intersection** de sa politique et de la limite. Elle ne donne jamais de droit par elle-même. Contenu : `dynamodb:PutItem`/`Query` sur `reviewguard-*`, écriture de journaux sur `/aws/lambda/reviewguard-*`, `bedrock:InvokeModel`, `bedrock:ApplyGuardrail`, `sns:Publish` sur `reviewguard-*`. **Aucun droit IAM.** Conséquence : un rôle créé par le pipeline ne peut pas devenir administrateur, même si on lui attache `AdministratorAccess`.

#### Les deux rôles (4 ressources)

| | `reviewguard-gha-plan` | `reviewguard-gha-apply` |
|---|---|---|
| Qui peut l'endosser (`sub`) | `repo:ALAOUISOSSISARA/reviewguard:pull_request` | `repo:ALAOUISOSSISARA/reviewguard:environment:production` |
| Condition | `StringEquals` sur `aud` et `sub` | `StringEquals` sur `aud` et `sub` |
| Droits | Lire l'état ; écrire **uniquement** `terraform.tfstate.tflock` | Lire/écrire l'état ; créer des rôles `reviewguard-*` **seulement avec la limite** ; gérer rôles et politiques `reviewguard-*` ; `PassRole` vers Lambda seulement |
| Interdictions | — | `Deny iam:*` sur les rôles `reviewguard-gha-*` et sur la limite ; `Deny iam:DeleteRolePermissionsBoundary` |

Choix de conception à retenir :

- `StringEquals` et non `StringLike` : avec `repo:ALAOUISOSSISARA/*` n'importe quel dépôt du compte pourrait endosser le rôle, avec `repo:*` n'importe quel dépôt GitHub.
- Un job qui utilise `environment: production` reçoit un `sub` portant `environment:production`, et plus le nom de branche : seul un déploiement approuvé obtient les droits d'écriture.
- Une PR venant d'un fork ne peut pas endosser `plan` : GitHub ne fournit pas de jeton OIDC utilisable dans ce cas, et le `sub` est signé par GitHub donc non falsifiable. Le vrai risque est une PR d'un collaborateur, d'où des droits d'écriture minimaux sur `plan`.
- Un `Deny` explicite l'emporte toujours sur un `Allow` : c'est ce qui rend `NoSelfEscalation` fiable.
- Le rôle `plan` n'a pas de limite car il n'a aucune action IAM : il ne peut créer aucun rôle.
- Élargir la limite se fait **en local avec `sara-admin`** depuis `bootstrap/`, jamais par le pipeline (c'est voulu).

### 2.6 `infra/` : backend et fournisseurs

- `infra/providers.tf` : Terraform ≥ 1.10, fournisseurs `aws ~> 6.0` et `archive ~> 2.0`, backend S3 (`bucket`, `key = reviewguard/terraform.tfstate`, `encrypt = true`, `use_lockfile = true`).
- `infra/variables.tf` : variable `owner` (valeur par défaut `ALAOUISOSSISARA`), utilisée dans `default_tags`.
- Cohérence vérifiée : la clé d'état `reviewguard/terraform.tfstate` et son fichier de verrou `reviewguard/terraform.tfstate.tflock` correspondent exactement aux chemins autorisés dans les politiques des rôles.
- `terraform init` n'a rien créé sur AWS : il configure le backend et télécharge les fournisseurs (aws v6.75.0, archive v2.8.1). Le fichier d'état n'apparaîtra dans S3 qu'au premier `apply` de l'étape 1.
- `.terraform.lock.hcl` va dans Git (il fige les versions des fournisseurs) ; le dossier `.terraform/` reste ignoré.

### 2.7 Commits de l'étape

| Commit | Contenu |
|---|---|
| `0dd762b` | `.gitignore` et journal |
| (intermédiaire) | bucket d'état (`providers.tf`, `state_bucket.tf`, lock file) |
| `707935c` | fournisseur OIDC |
| `0459726` | limite de permissions |
| `217f9e7` | rôle `gha-plan` |
| `74eada8` | rôle `gha-apply` |
| `d165985` | backend S3 et fournisseurs d'`infra/` |

### 2.8 Incidents et ce qu'ils enseignent

1. **Session expirée** (`login session has expired`) : les identifiants temporaires expirent, c'est leur fonction. Remède : `aws login`.
2. **`roles.tf` pollué** : un copier-coller trop large a inséré du texte de terminal dans le fichier, d'où des dizaines d'erreurs de syntaxe. Remède : `git checkout -- bootstrap/roles.tf`, puis coller uniquement le HCL. Réflexe : vérifier que la dernière ligne du fichier est `}`.
3. **Mauvais dossier** : `terraform validate` a répondu « valide » depuis la racine, sur une configuration vide. Un résultat positif n'a de sens que dans le bon dossier ; regarder le prompt avant de lancer.
4. **`^[[200~`** dans le terminal : séquence de collage « bracketed paste » sans conséquence.

### 2.9 Limites connues, à traiter plus tard

- Le rôle `plan` ne peut pas encore lire l'état réel des ressources de l'application (DynamoDB, Lambda...) : droits de lecture à ajouter à l'étape 2.
- Le rôle `apply` ne peut pas encore créer de table, de Lambda ou d'API : droits à ajouter à l'étape 2. Un déploiement par le pipeline échouerait aujourd'hui, c'est attendu.
- `iam:AttachRolePolicy` est large (il pourrait attacher `AdministratorAccess` à un rôle `reviewguard-*`). Le risque est borné par la limite, mais il faudra resserrer avec une condition sur les ARN de politiques autorisés.
- Le `Resource: "*"` du `Deny iam:DeleteRolePermissionsBoundary` est la seule exception à la règle 2.3.3, justifiée en commentaire.
- La limite autorise `bedrock:InvokeModel` sur `foundation-model/*` : l'identifiant exact du modèle n'est connu qu'à l'étape 3.

### 2.10 Vérifications finales

- [x] `sara-admin` avec MFA, sans clé d'accès
- [x] Budget créé, e-mail vérifié
- [x] Bucket d'état versionné, accès public bloqué
- [x] Fournisseur OIDC créé
- [x] `terraform -chdir=infra init` réussi
- [x] `.tfstate` ignoré par Git (`git check-ignore`)
- [ ] Console : `gha-plan` → Relations d'approbation → `sub` se termine par `pull_request`
- [ ] Console : `gha-apply` → Relations d'approbation → `sub` se termine par `environment:production`
- [ ] Console : MFA root actif (à reconfirmer une fois)
- [ ] Activités « Explorer AWS » : budget fait, Lambda et terrain de jeu Bedrock restent

### 2.11 Prochaine étape

**Étape 1 : API en Terraform** (nouvelle conversation). Avant de commencer, faire dans la console l'activité « Créer une application Web avec AWS Lambda » (crédits). Rappel : `terraform destroy` sur `infra/` à la fin de chaque séance ; `bootstrap/` reste en place.

Question laissée ouverte : le rôle `apply` peut écrire dans `reviewguard/*` du bucket. Pourquoi `bootstrap/` ne doit-il jamais utiliser ce même backend ? (Réponse : si `bootstrap/` y stockait son état, le pipeline pourrait lire et réécrire l'état de ses propres rôles, donc la configuration qui le limite ; de plus, on retomberait dans le cercle œuf/poule pour recréer le bucket.)