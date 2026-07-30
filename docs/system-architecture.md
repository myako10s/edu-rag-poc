# 学習指導支援システム PoC (MVP) — システム構成

Azure / Microsoft Foundry を採用した、生徒・教員向け学習指導支援システムのPoC構成案。

## 1. アクターとユースケース

| アクター | できること | MVPでの実現方法 |
|---|---|---|
| 教員 | 成績・学習進捗・苦手分野の分析、指導プラン・授業プランのチャット相談 | 教員用エージェント(成績DB照会ツール + RAG検索) |
| 生徒 | 苦手分野の復習、学習方法のアドバイス、チャット相談 | 生徒用エージェント(本人の進捗照会 + RAG検索) |
| 教育委員会・学校 | 指導要領などのRAGリソース登録・更新 | 管理ポータルからBlobへアップロード → 自動インデックス |
| コンテンツ業者 | 教科書・参考書のRAGリソース登録・更新 | 同上(業者専用の格納領域・メタデータ付与) |

## 2. 全体構成図

```mermaid
flowchart LR
    subgraph Users["利用者"]
        T["教員"]
        S["生徒"]
        A["教育委員会・学校<br/>コンテンツ業者"]
    end

    subgraph Front["フロントエンド"]
        WEB["Webアプリ(チャットUI + 分析ダッシュボード)<br/>Azure App Service"]
        ADM["管理ポータル(RAGリソース管理)<br/>同一アプリ内の管理画面"]
    end

    ENTRA["Microsoft Entra ID<br/>認証・ロール管理<br/>(教員/生徒/管理者/業者)"]

    subgraph API["バックエンドAPI"]
        BE["APIアプリ<br/>Azure Container Apps<br/>Microsoft Agent Framework"]
    end

    subgraph Foundry["Microsoft Foundry"]
        AGS["Foundry Agent Service<br/>・教員用エージェント<br/>・生徒用エージェント"]
        LLM["モデルデプロイ<br/>gpt-5-mini(チャット)<br/>text-embedding-3-large"]
        CS["コンテンツフィルター<br/>(Azure AI Content Safety)"]
    end

    subgraph RAGLayer["RAG基盤"]
        AIS["Azure AI Search<br/>エージェント検索(Foundry IQ)<br/>index: curriculum / textbook"]
    end

    subgraph Data["データ層"]
        BLOB["Azure Blob Storage<br/>原本文書(指導要領・教科書等)"]
        SQLDB["Azure SQL Database<br/>成績・学習進捗・苦手分析"]
        COSMOS["Azure Cosmos DB<br/>会話履歴・指導プラン保存"]
    end

    subgraph Ingest["取り込みパイプライン"]
        FUNC["Azure Functions<br/>Blobトリガー"]
        DI["Azure AI Document Intelligence<br/>PDF解析・構造抽出"]
    end

    MON["Azure Monitor /<br/>Application Insights<br/>+ Foundry 評価・トレース"]

    T --> WEB
    S --> WEB
    A --> ADM
    WEB --> ENTRA
    WEB --> BE
    ADM --> BLOB
    BE --> AGS
    AGS --> LLM
    AGS --> CS
    AGS -- "検索ツール" --> AIS
    AGS -- "関数ツール(成績照会)" --> BE
    BE --> SQLDB
    BE --> COSMOS
    BLOB --> FUNC
    FUNC --> DI
    DI --> FUNC
    FUNC -- "チャンク化・埋め込み・登録" --> AIS
    BE -.-> MON
    AGS -.-> MON
```

## 3. 採用サービスと役割

| レイヤー | サービス | 役割・選定理由 |
|---|---|---|
| フロントエンド | **Azure App Service** | 教員・生徒・管理者をロール別画面で提供。PoCでは1アプリに集約 |
| 認証 | **Microsoft Entra ID** | 学校のMicrosoft 365テナントと統合可能。アプリロール(teacher / student / admin / vendor)でアクセス制御 |
| API / オーケストレーション | **Azure Container Apps** + **Microsoft Agent Framework** | エージェント呼び出し・成績DB照会・履歴管理のAPI。Agent FrameworkはFoundry推奨SDK(Semantic Kernel後継) |
| AI基盤 | **Microsoft Foundry(Foundry Agent Service)** | エージェントの実行基盤。会話スレッド管理・ツール呼び出し・コンテンツ安全性を担う |
| モデル | **gpt-5-mini**(チャット)/ **text-embedding-3-large**(埋め込み) | PoCはコスト重視で軽量モデルから開始し、必要に応じて上位モデルへ切替 |
| 検索(RAG) | **Azure AI Search(エージェント検索 / Foundry IQ)** | 指導要領・教科書のハイブリッド検索 + セマンティックランク。出典引用付き回答 |
| 文書取り込み | **Azure Functions** + **Azure AI Document Intelligence** | Blobアップロードを起点にPDF解析 → チャンク化 → 埋め込み → インデックス登録を自動化 |
| 構造化データ | **Azure SQL Database** | テスト成績・学習進捗・苦手分野。エージェントから関数ツール経由で照会 |
| 会話・成果物 | **Azure Cosmos DB** | 会話履歴、作成した指導プラン・授業プランの保存 |
| 監視 | **Azure Monitor / Application Insights** + **Foundry の評価・トレース機能** | トークン消費・回答品質・エラーの観測 |

## 4. 主要フロー

### 4-1. RAGリソース登録(教育委員会・コンテンツ業者)

```mermaid
sequenceDiagram
    actor V as 教育委員会 / 業者
    participant P as 管理ポータル
    participant B as Blob Storage
    participant F as Azure Functions
    participant D as Document Intelligence
    participant AI as Azure AI Search

    V->>P: 文書アップロード(指導要領 / 教科書 PDF)
    P->>B: 保存(提供元・教科・学年メタデータ付与)
    B-->>F: Blobトリガー
    F->>D: PDF解析(レイアウト・表・見出し抽出)
    D-->>F: 構造化テキスト
    F->>F: チャンク化 + 埋め込み生成(embeddingモデル)
    F->>AI: インデックス登録(メタデータ付き)
    Note over AI: 更新時は同一ドキュメントIDで差し替え
```

### 4-2. 教員の指導プラン相談

```mermaid
sequenceDiagram
    actor T as 教員
    participant W as Webアプリ
    participant BE as API(Agent Framework)
    participant AG as Foundry Agent Service
    participant SQL as SQL DB(成績)
    participant AI as AI Search

    T->>W: 「A組の数学の苦手分野を分析して指導プランを」
    W->>BE: チャット送信(Entra IDトークン)
    BE->>AG: エージェント実行(教員ロール)
    AG->>BE: 関数ツール: 成績・進捗照会
    BE->>SQL: クラス成績クエリ(担当クラスのみ)
    SQL-->>AG: 成績・苦手分野データ
    AG->>AI: 検索ツール: 指導要領・教材の該当単元
    AI-->>AG: 関連チャンク + 出典
    AG-->>W: 分析結果 + 指導プラン案(出典引用付き)
    BE->>BE: プランをCosmos DBに保存
```

生徒のフローも同型で、照会範囲が「本人の成績・進捗のみ」に制限され、回答は学習アドバイス向けのシステムプロンプトとコンテンツフィルターを通る。

## 5. データ設計の要点

- **検索インデックス**: `curriculum`(指導要領・学校資料)と `textbook`(教科書・参考書)の2インデックス、または1インデックス + `source_type` フィルター。各チャンクに `教科 / 学年 / 単元 / 提供元 / バージョン` メタデータを付与し、エージェントが絞り込み検索。
- **成績データ**: PoCでは CSV 取込(Functions)で `students / tests / scores / progress` テーブルに投入。苦手分析は「単元別平均点・正答率」のSQL集計 + LLMによる解釈で開始(MLは後回し)。
- **アクセス制御**: 教員は担当クラスのみ、生徒は本人データのみ。API層で Entra ID のロール・クレームに基づき行レベルで制御(エージェントに直接DB権限を与えない)。

## 6. セキュリティ・未成年配慮

- 認証は Entra ID 必須。生徒アカウントは学校発行(Entra ID)を想定。
- 個人情報(成績)は AI Search のインデックスに**入れない**。RAGは公開性の高い教材系のみ、個人データは実行時に関数ツールで取得しプロンプト内でのみ使用。
- Foundry のコンテンツフィルター(自傷・暴力等)を生徒向けに厳しめに設定。教育目的外の相談は所定の窓口案内へ誘導するようシステムプロンプトで制御。
- ツール呼び出し回数の上限設定・トークン使用量の監視で暴走とコスト超過を防止。

## 7. MVPスコープと拡張

**MVPに含める:**
1. 1つのWebアプリ(教員/生徒/管理のロール別画面)
2. エージェント2種(教員用・生徒用)+ AI Search 1サービス
3. PDFアップロード → 自動インデックスのパイプライン
4. 成績CSV取込と単元別集計ツール

**PoC後の拡張候補:**
- Foundry の評価機能による回答品質の定量評価(正確性・グラウンディング)
- 授業プランのテンプレート出力(Word/PowerPoint生成)
- LMS(Teams for Education 等)との連携、成績の自動連係
- マルチテナント化(学校ごとのデータ分離)、閉域化(Private Endpoint / VNet)
