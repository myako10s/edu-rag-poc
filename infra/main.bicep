targetScope = 'subscription'

@minLength(1)
@maxLength(64)
@description('azd 環境名。リソースグループ名とリソース名のシードに使う')
param environmentName string

@minLength(1)
@description('主要リソースのリージョン(Web/API/DB など)')
param location string

@description('AI 関連リソース(Foundry / AI Search / Document Intelligence)のリージョン。モデルのクォータがあるリージョンを指定する')
param aiLocation string = 'eastus2'

@description('デプロイ実行者のオブジェクトID。SQL の Entra 管理者と開発用 RBAC に使う')
param principalId string

@description('SQL Server の Entra 管理者として表示するログイン名(実行者の UPN)')
param sqlAdminLoginName string

@description('チャット用モデル')
param chatModelName string = 'gpt-5-mini'
param chatModelVersion string = '2025-08-07'
param chatModelCapacity int = 30

@description('埋め込み用モデル')
param embeddingModelName string = 'text-embedding-3-large'
param embeddingModelVersion string = '1'
param embeddingModelCapacity int = 50

var tags = { 'azd-env-name': environmentName }
var resourceToken = toLower(uniqueString(subscription().id, environmentName))

resource rg 'Microsoft.Resources/resourceGroups@2024-03-01' = {
  name: 'rg-${environmentName}'
  location: location
  tags: tags
}

module monitoring 'modules/monitoring.bicep' = {
  scope: rg
  name: 'monitoring'
  params: {
    location: location
    tags: tags
    logAnalyticsName: 'log-${resourceToken}'
    appInsightsName: 'appi-${resourceToken}'
  }
}

module ai 'modules/ai.bicep' = {
  scope: rg
  name: 'ai'
  params: {
    location: aiLocation
    tags: tags
    foundryName: 'aif-${resourceToken}'
    projectName: 'edu-rag'
    searchName: 'srch-${resourceToken}'
    docIntelName: 'di-${resourceToken}'
    chatModelName: chatModelName
    chatModelVersion: chatModelVersion
    chatModelCapacity: chatModelCapacity
    embeddingModelName: embeddingModelName
    embeddingModelVersion: embeddingModelVersion
    embeddingModelCapacity: embeddingModelCapacity
  }
}

module data 'modules/data.bicep' = {
  scope: rg
  name: 'data'
  params: {
    location: location
    tags: tags
    storageName: 'st${resourceToken}'
    sqlServerName: 'sql-${resourceToken}'
    sqlDatabaseName: 'edudb'
    cosmosName: 'cosmos-${resourceToken}'
    sqlAdminObjectId: principalId
    sqlAdminLoginName: sqlAdminLoginName
  }
}

module hosting 'modules/hosting.bicep' = {
  scope: rg
  name: 'hosting'
  params: {
    location: location
    tags: tags
    appServicePlanName: 'plan-${resourceToken}'
    webAppName: 'web-${resourceToken}'
    functionAppName: 'func-${resourceToken}'
    containerAppsEnvName: 'cae-${resourceToken}'
    apiContainerAppName: 'ca-api-${resourceToken}'
    containerRegistryName: 'cr${resourceToken}'
    logAnalyticsName: monitoring.outputs.logAnalyticsName
    appInsightsConnectionString: monitoring.outputs.appInsightsConnectionString
    storageName: data.outputs.storageName
    foundryEndpoint: ai.outputs.foundryEndpoint
    foundryProjectEndpoint: ai.outputs.projectEndpoint
    searchEndpoint: ai.outputs.searchEndpoint
    docIntelEndpoint: ai.outputs.docIntelEndpoint
    sqlServerFqdn: data.outputs.sqlServerFqdn
    sqlDatabaseName: data.outputs.sqlDatabaseName
    cosmosEndpoint: data.outputs.cosmosEndpoint
    chatDeploymentName: chatModelName
    embeddingDeploymentName: embeddingModelName
  }
}

module rbac 'modules/rbac.bicep' = {
  scope: rg
  name: 'rbac'
  params: {
    foundryName: ai.outputs.foundryName
    searchName: ai.outputs.searchName
    docIntelName: ai.outputs.docIntelName
    storageName: data.outputs.storageName
    cosmosName: data.outputs.cosmosName
    apiPrincipalId: hosting.outputs.apiPrincipalId
    functionPrincipalId: hosting.outputs.functionPrincipalId
    userPrincipalId: principalId
  }
}

output AZURE_RESOURCE_GROUP string = rg.name
output AZURE_LOCATION string = location
output AZURE_TENANT_ID string = tenant().tenantId
output AZURE_CONTAINER_REGISTRY_ENDPOINT string = hosting.outputs.containerRegistryLoginServer
output AZURE_FOUNDRY_ENDPOINT string = ai.outputs.foundryEndpoint
output AZURE_FOUNDRY_PROJECT_ENDPOINT string = ai.outputs.projectEndpoint
output AZURE_FOUNDRY_CHAT_DEPLOYMENT string = chatModelName
output AZURE_FOUNDRY_EMBEDDING_DEPLOYMENT string = embeddingModelName
output AZURE_SEARCH_ENDPOINT string = ai.outputs.searchEndpoint
output AZURE_DOCINTEL_ENDPOINT string = ai.outputs.docIntelEndpoint
output AZURE_STORAGE_ACCOUNT string = data.outputs.storageName
output AZURE_SQL_SERVER string = data.outputs.sqlServerFqdn
output AZURE_SQL_DATABASE string = data.outputs.sqlDatabaseName
output AZURE_COSMOS_ENDPOINT string = data.outputs.cosmosEndpoint
output WEB_URI string = hosting.outputs.webUri
output API_URI string = hosting.outputs.apiUri
