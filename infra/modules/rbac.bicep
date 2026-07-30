// キーレス運用のためのロール割り当て。
// API / 取り込みFunction / 開発者(principalId)にそれぞれ最小限のデータプレーン権限を付与する
param foundryName string
param searchName string
param docIntelName string
param storageName string
param cosmosName string
param apiPrincipalId string
param functionPrincipalId string
param userPrincipalId string

var roles = {
  azureAiUser: '53ca6127-db72-4b80-b1b0-d745d6d5456d'
  cognitiveServicesOpenAiUser: '5e0bd9bd-7b93-4f28-af87-19fc36ad61bd'
  cognitiveServicesUser: 'a97b65f3-24c7-4388-baec-2e87135dc908'
  searchIndexDataReader: '1407120a-92aa-4202-b7e9-c0e197c71c8f'
  searchIndexDataContributor: '8ebe5a00-799e-43f5-93ac-243d3dce84a7'
  searchServiceContributor: '7ca78c08-252a-4471-8644-bb5ff32d4ba0'
  storageBlobDataOwner: 'b7e6dc6d-f1e8-4753-8033-0f276bb0955b'
  storageBlobDataContributor: 'ba92f5b4-2d11-453d-a403-e96b0029c9fe'
  storageQueueDataContributor: '974c5e8b-45b9-4653-ba55-5f855dd0fb88'
}

resource foundry 'Microsoft.CognitiveServices/accounts@2025-04-01-preview' existing = {
  name: foundryName
}

resource search 'Microsoft.Search/searchServices@2024-06-01-preview' existing = {
  name: searchName
}

resource docIntel 'Microsoft.CognitiveServices/accounts@2025-04-01-preview' existing = {
  name: docIntelName
}

resource storage 'Microsoft.Storage/storageAccounts@2023-05-01' existing = {
  name: storageName
}

resource cosmos 'Microsoft.DocumentDB/databaseAccounts@2024-11-15' existing = {
  name: cosmosName
}

// --- API (Container Apps) ---
var apiFoundryRoles = [roles.azureAiUser, roles.cognitiveServicesOpenAiUser]

resource apiFoundry 'Microsoft.Authorization/roleAssignments@2022-04-01' = [
  for role in apiFoundryRoles: {
    name: guid(foundry.id, apiPrincipalId, role)
    scope: foundry
    properties: {
      principalId: apiPrincipalId
      principalType: 'ServicePrincipal'
      roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', role)
    }
  }
]

resource apiSearch 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(search.id, apiPrincipalId, roles.searchIndexDataReader)
  scope: search
  properties: {
    principalId: apiPrincipalId
    principalType: 'ServicePrincipal'
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', roles.searchIndexDataReader)
  }
}

// --- 取り込み Function ---
var funcSearchRoles = [roles.searchIndexDataContributor, roles.searchServiceContributor]
var funcStorageRoles = [roles.storageBlobDataOwner, roles.storageQueueDataContributor]

resource funcFoundry 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(foundry.id, functionPrincipalId, roles.cognitiveServicesOpenAiUser)
  scope: foundry
  properties: {
    principalId: functionPrincipalId
    principalType: 'ServicePrincipal'
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', roles.cognitiveServicesOpenAiUser)
  }
}

resource funcDocIntel 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(docIntel.id, functionPrincipalId, roles.cognitiveServicesUser)
  scope: docIntel
  properties: {
    principalId: functionPrincipalId
    principalType: 'ServicePrincipal'
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', roles.cognitiveServicesUser)
  }
}

resource funcSearch 'Microsoft.Authorization/roleAssignments@2022-04-01' = [
  for role in funcSearchRoles: {
    name: guid(search.id, functionPrincipalId, role)
    scope: search
    properties: {
      principalId: functionPrincipalId
      principalType: 'ServicePrincipal'
      roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', role)
    }
  }
]

resource funcStorage 'Microsoft.Authorization/roleAssignments@2022-04-01' = [
  for role in funcStorageRoles: {
    name: guid(storage.id, functionPrincipalId, role)
    scope: storage
    properties: {
      principalId: functionPrincipalId
      principalType: 'ServicePrincipal'
      roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', role)
    }
  }
]

// --- Cosmos DB データプレーン(組み込みロール) ---
resource cosmosApiRole 'Microsoft.DocumentDB/databaseAccounts/sqlRoleAssignments@2024-11-15' = {
  parent: cosmos
  name: guid(cosmos.id, apiPrincipalId, 'data-contributor')
  properties: {
    principalId: apiPrincipalId
    roleDefinitionId: '${cosmos.id}/sqlRoleDefinitions/00000000-0000-0000-0000-000000000002'
    scope: cosmos.id
  }
}

// --- 開発者(ローカル開発用) ---
var userFoundryRoles = [roles.azureAiUser, roles.cognitiveServicesOpenAiUser]

resource userFoundry 'Microsoft.Authorization/roleAssignments@2022-04-01' = [
  for role in userFoundryRoles: if (!empty(userPrincipalId)) {
    name: guid(foundry.id, userPrincipalId, role)
    scope: foundry
    properties: {
      principalId: userPrincipalId
      principalType: 'User'
      roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', role)
    }
  }
]

resource userSearch 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (!empty(userPrincipalId)) {
  name: guid(search.id, userPrincipalId, roles.searchIndexDataContributor)
  scope: search
  properties: {
    principalId: userPrincipalId
    principalType: 'User'
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', roles.searchIndexDataContributor)
  }
}

resource userStorage 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (!empty(userPrincipalId)) {
  name: guid(storage.id, userPrincipalId, roles.storageBlobDataContributor)
  scope: storage
  properties: {
    principalId: userPrincipalId
    principalType: 'User'
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', roles.storageBlobDataContributor)
  }
}

resource cosmosUserRole 'Microsoft.DocumentDB/databaseAccounts/sqlRoleAssignments@2024-11-15' = if (!empty(userPrincipalId)) {
  parent: cosmos
  name: guid(cosmos.id, userPrincipalId, 'data-contributor')
  properties: {
    principalId: userPrincipalId
    roleDefinitionId: '${cosmos.id}/sqlRoleDefinitions/00000000-0000-0000-0000-000000000002'
    scope: cosmos.id
  }
  dependsOn: [cosmosApiRole]
}
