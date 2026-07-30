param location string
param tags object
param foundryName string
param projectName string
param searchName string
param docIntelName string
param chatModelName string
param chatModelVersion string
param chatModelCapacity int
param embeddingModelName string
param embeddingModelVersion string
param embeddingModelCapacity int

// Microsoft Foundry (AI Services アカウント + プロジェクト)
resource foundry 'Microsoft.CognitiveServices/accounts@2025-04-01-preview' = {
  name: foundryName
  location: location
  tags: tags
  kind: 'AIServices'
  sku: { name: 'S0' }
  identity: { type: 'SystemAssigned' }
  properties: {
    allowProjectManagement: true
    customSubDomainName: foundryName
    publicNetworkAccess: 'Enabled'
    disableLocalAuth: true
  }
}

resource project 'Microsoft.CognitiveServices/accounts/projects@2025-04-01-preview' = {
  parent: foundry
  name: projectName
  location: location
  tags: tags
  identity: { type: 'SystemAssigned' }
  properties: {
    displayName: '学習指導支援 PoC'
    description: '生徒・教員向け学習指導支援エージェントのPoCプロジェクト'
  }
}

// モデルデプロイは同時実行できないため直列化する
var modelDeployments = [
  {
    name: chatModelName
    version: chatModelVersion
    capacity: chatModelCapacity
  }
  {
    name: embeddingModelName
    version: embeddingModelVersion
    capacity: embeddingModelCapacity
  }
]

@batchSize(1)
resource deployments 'Microsoft.CognitiveServices/accounts/deployments@2025-04-01-preview' = [
  for model in modelDeployments: {
    parent: foundry
    name: model.name
    sku: {
      name: 'GlobalStandard'
      capacity: model.capacity
    }
    properties: {
      model: {
        format: 'OpenAI'
        name: model.name
        version: model.version
      }
    }
  }
]

// Azure AI Search(RAG インデックス)
resource search 'Microsoft.Search/searchServices@2024-06-01-preview' = {
  name: searchName
  location: location
  tags: tags
  sku: { name: 'basic' }
  identity: { type: 'SystemAssigned' }
  properties: {
    replicaCount: 1
    partitionCount: 1
    hostingMode: 'default'
    semanticSearch: 'free'
    publicNetworkAccess: 'enabled'
    disableLocalAuth: true
  }
}

// Document Intelligence(PDF 解析)
resource docIntel 'Microsoft.CognitiveServices/accounts@2025-04-01-preview' = {
  name: docIntelName
  location: location
  tags: tags
  kind: 'FormRecognizer'
  sku: { name: 'S0' }
  identity: { type: 'SystemAssigned' }
  properties: {
    customSubDomainName: docIntelName
    publicNetworkAccess: 'Enabled'
    disableLocalAuth: true
  }
}

output foundryName string = foundry.name
output foundryEndpoint string = foundry.properties.endpoint
output projectEndpoint string = 'https://${foundryName}.services.ai.azure.com/api/projects/${projectName}'
output searchName string = search.name
output searchEndpoint string = 'https://${search.name}.search.windows.net'
output docIntelName string = docIntel.name
output docIntelEndpoint string = docIntel.properties.endpoint
