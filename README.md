# edu-rag-poc

生徒・教員向け学習指導支援システムのPoC (MVP)。Azure / Microsoft Foundry を使ったRAG構成。

## アクター

- **教員** — 成績・学習進捗・苦手分野の分析、指導プラン・授業プランのチャット相談
- **生徒** — 苦手分野の復習、学習方法のアドバイス、チャット相談
- **教育委員会・学校** — 指導要領などのRAGリソース登録・更新
- **コンテンツ業者** — 教科書・参考書のRAGリソース登録・更新

## ドキュメント

- [システム構成](docs/system-architecture.md) — アーキテクチャ、採用サービス、主要フロー、MVPスコープ
- [インフラ (Bicep / azd)](infra/README.md) — Azureリソース定義とデプロイ手順

## デプロイ

```bash
azd auth login
azd provision
```

詳細は [infra/README.md](infra/README.md) を参照。

## ステータス

- [x] システム設計・画面イメージ
- [x] Azureリソース定義 (Bicep / azd)
- [ ] アプリ実装 (src/web, src/api, src/ingest)
