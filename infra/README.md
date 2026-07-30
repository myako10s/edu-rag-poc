# インフラ (Bicep / azd)

[システム構成](../docs/system-architecture.md) に対応するAzureリソース定義。Azure Developer CLI (azd) でプロビジョニングする。

## 構成

| ファイル | 内容 |
|---|---|
| `main.bicep` | サブスクリプションスコープ。リソースグループ作成と各モジュール呼び出し |
| `modules/monitoring.bicep` | Log Analytics + Application Insights |
| `modules/ai.bicep` | Microsoft Foundry(アカウント + プロジェクト + モデルデプロイ)、Azure AI Search、Document Intelligence |
| `modules/data.bicep` | Blob Storage、Azure SQL(サーバーレス)、Cosmos DB(サーバーレス) |
| `modules/hosting.bicep` | App Service(Web)、Functions(取り込み)、Container Apps(API)+ ACR |
| `modules/rbac.bicep` | マネージドID・開発者へのデータプレーンロール割り当て |

すべて**キーレス**(Entra ID + マネージドID)。APIキーは発行・保存しない(`disableLocalAuth: true` / `allowSharedKeyAccess: false`)。

## デプロイ手順

```bash
azd auth login
```

```bash
azd provision
```

初回は環境名とサブスクリプション、リージョンを聞かれる。`AZURE_SQL_ADMIN_LOGIN`(SQLのEntra管理者として表示する自分のUPN)は**必須**なので事前に設定する:

```bash
azd env new edu-rag-dev
azd env set AZURE_SQL_ADMIN_LOGIN <自分のUPN(サインインに使うメールアドレス)>
azd env set AZURE_LOCATION japaneast
azd env set AZURE_AI_LOCATION eastus2
```

## リージョンについて

- 一般リソース(`AZURE_LOCATION`)は `japaneast` を既定にしている。
- AI リソース(`AZURE_AI_LOCATION`)は既定 `eastus2`。`gpt-5-mini` のGlobalStandardクォータがあるリージョンを指定すること。japaneast で必要なモデルのクォータが取れるなら同一リージョンに寄せてよい。

## プロビジョニング後に必要な手動ステップ

1. **AI Search インデックス作成** — インデックス定義はデータプレーン操作のためBicepでは作れない。取り込みFunction初回起動時に作成する実装とするか、`az rest` / SDK で作成する。
2. **SQL スキーマ適用** — `students / tests / scores / progress` テーブルのDDLを適用(Entra認証で接続。ローカルIPをファイアウォールに追加: `az sql server firewall-rule create`)。
3. **マネージドIDのSQLユーザー作成** — API(Container App)のIDをDBユーザーとして追加:
   ```sql
   CREATE USER [ca-api-<token>] FROM EXTERNAL PROVIDER;
   ALTER ROLE db_datareader ADD MEMBER [ca-api-<token>];
   ```
4. **Entra ID アプリ登録** — Web/APIの認証(教員・生徒・管理者・業者のアプリロール)はPoCの実装フェーズで設定。
5. **エージェント作成** — Foundryプロジェクト内の教員用・生徒用エージェントはAPI起動時にMicrosoft Agent Framework(`AIProjectClient`)から作成する。

## コストの目安(PoC想定)

- 常時課金: App Service B1(約2千円/月)、AI Search Basic(約1万円/月)が主。
- 従量: モデル(gpt-5-mini / embedding)、SQLサーバーレス(自動一時停止60分)、Cosmosサーバーレス、Functions。
- 使わない期間は `azd down` で全削除できる(リソースグループごと削除)。

## 未対応(PoCスコープ外)

- 閉域化(Private Endpoint / VNet統合)・WAF
- CMK暗号化、Azure Policy によるガバナンス
- マルチテナント分離(学校ごとのRG/インデックス分割)
