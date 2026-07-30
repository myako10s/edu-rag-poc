param location string
param tags object
param appServicePlanName string
param webAppName string
param functionAppName string
param containerAppsEnvName string
param apiContainerAppName string
param containerRegistryName string
param logAnalyticsName string
param appInsightsConnectionString string
param storageName string
param foundryEndpoint string
param foundryProjectEndpoint string
param searchEndpoint string
param docIntelEndpoint string
param sqlServerFqdn string
param sqlDatabaseName string
param cosmosEndpoint string
param chatDeploymentName string
param embeddingDeploymentName string

resource logAnalytics 'Microsoft.OperationalInsights/workspaces@2023-09-01' existing = {
  name: logAnalyticsName
}

// App Service プラン(Web + 取り込みFunctionを同居)
resource plan 'Microsoft.Web/serverfarms@2024-04-01' = {
  name: appServicePlanName
  location: location
  tags: tags
  kind: 'linux'
  sku: { name: 'B1' }
  properties: {
    reserved: true
  }
}

// フロントエンド Web アプリ
resource webApp 'Microsoft.Web/sites@2024-04-01' = {
  name: webAppName
  location: location
  tags: union(tags, { 'azd-service-name': 'web' })
  identity: { type: 'SystemAssigned' }
  properties: {
    serverFarmId: plan.id
    httpsOnly: true
    siteConfig: {
      linuxFxVersion: 'NODE|20-lts'
      alwaysOn: true
      appSettings: [
        { name: 'APPLICATIONINSIGHTS_CONNECTION_STRING', value: appInsightsConnectionString }
        { name: 'API_BASE_URL', value: 'https://${apiApp.properties.configuration.ingress.fqdn}' }
        { name: 'SCM_DO_BUILD_DURING_DEPLOYMENT', value: 'true' }
      ]
    }
  }
}

// 取り込みパイプライン Function(Blobトリガー)
resource functionApp 'Microsoft.Web/sites@2024-04-01' = {
  name: functionAppName
  location: location
  tags: union(tags, { 'azd-service-name': 'ingest' })
  kind: 'functionapp,linux'
  identity: { type: 'SystemAssigned' }
  properties: {
    serverFarmId: plan.id
    httpsOnly: true
    siteConfig: {
      linuxFxVersion: 'Python|3.11'
      alwaysOn: true
      appSettings: [
        { name: 'FUNCTIONS_EXTENSION_VERSION', value: '~4' }
        { name: 'FUNCTIONS_WORKER_RUNTIME', value: 'python' }
        { name: 'AzureWebJobsStorage__accountName', value: storageName }
        { name: 'APPLICATIONINSIGHTS_CONNECTION_STRING', value: appInsightsConnectionString }
        { name: 'STORAGE_BLOB_ENDPOINT', value: 'https://${storageName}.blob.${environment().suffixes.storage}' }
        { name: 'FOUNDRY_ENDPOINT', value: foundryEndpoint }
        { name: 'EMBEDDING_DEPLOYMENT', value: embeddingDeploymentName }
        { name: 'SEARCH_ENDPOINT', value: searchEndpoint }
        { name: 'DOCINTEL_ENDPOINT', value: docIntelEndpoint }
      ]
    }
  }
}

// API 用 Container Apps
resource acr 'Microsoft.ContainerRegistry/registries@2023-11-01-preview' = {
  name: containerRegistryName
  location: location
  tags: tags
  sku: { name: 'Basic' }
  properties: {
    adminUserEnabled: false
  }
}

resource containerAppsEnv 'Microsoft.App/managedEnvironments@2024-10-02-preview' = {
  name: containerAppsEnvName
  location: location
  tags: tags
  properties: {
    appLogsConfiguration: {
      destination: 'log-analytics'
      logAnalyticsConfiguration: {
        customerId: logAnalytics.properties.customerId
        sharedKey: logAnalytics.listKeys().primarySharedKey
      }
    }
  }
}

resource apiApp 'Microsoft.App/containerApps@2024-10-02-preview' = {
  name: apiContainerAppName
  location: location
  tags: union(tags, { 'azd-service-name': 'api' })
  identity: { type: 'SystemAssigned' }
  properties: {
    managedEnvironmentId: containerAppsEnv.id
    configuration: {
      ingress: {
        external: true
        targetPort: 80
      }
      registries: [
        {
          server: acr.properties.loginServer
          identity: 'system'
        }
      ]
    }
    template: {
      containers: [
        {
          // azd deploy が実イメージに置き換えるまでのプレースホルダー
          name: 'api'
          image: 'mcr.microsoft.com/azuredocs/containerapps-helloworld:latest'
          resources: {
            cpu: json('0.5')
            memory: '1Gi'
          }
          env: [
            { name: 'APPLICATIONINSIGHTS_CONNECTION_STRING', value: appInsightsConnectionString }
            { name: 'FOUNDRY_PROJECT_ENDPOINT', value: foundryProjectEndpoint }
            { name: 'CHAT_DEPLOYMENT', value: chatDeploymentName }
            { name: 'SEARCH_ENDPOINT', value: searchEndpoint }
            { name: 'SQL_SERVER', value: sqlServerFqdn }
            { name: 'SQL_DATABASE', value: sqlDatabaseName }
            { name: 'COSMOS_ENDPOINT', value: cosmosEndpoint }
          ]
        }
      ]
      scale: {
        minReplicas: 0
        maxReplicas: 2
      }
    }
  }
}

// 初回プロビジョニングは MCR の公開プレースホルダーイメージを使うため ACR 認証は不要。
// azd deploy までにシステムIDへ AcrPull を付与しておく
var acrPullRoleId = subscriptionResourceId('Microsoft.Authorization/roleDefinitions', '7f951dda-4ed3-4680-a7ca-43fe172d538d')

resource acrPull 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(acr.id, apiApp.id, acrPullRoleId)
  scope: acr
  properties: {
    principalId: apiApp.identity.principalId
    principalType: 'ServicePrincipal'
    roleDefinitionId: acrPullRoleId
  }
}

output webUri string = 'https://${webApp.properties.defaultHostName}'
output apiUri string = 'https://${apiApp.properties.configuration.ingress.fqdn}'
output containerRegistryLoginServer string = acr.properties.loginServer
output apiPrincipalId string = apiApp.identity.principalId
output functionPrincipalId string = functionApp.identity.principalId
output webPrincipalId string = webApp.identity.principalId
