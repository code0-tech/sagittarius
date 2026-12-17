---
title: storageFoldersCreate
---

Create a folder in the file tree of a project.

## Arguments

| Name | Type | Description |
|------|------|-------------|
| `clientMutationId` | [`String`](../scalar/string.md) | A unique identifier for the client performing the mutation. |
| `name` | [`String!`](../scalar/string.md) | Name of the folder. |
| `parentId` | [`StorageFolderID`](../scalar/storagefolderid.md) | Parent folder, the root when omitted. |
| `projectId` | [`NamespaceProjectID!`](../scalar/namespaceprojectid.md) | Project to create the folder in. |

## Fields

| Name | Type | Description |
|------|------|-------------|
| `clientMutationId` | [`String`](../scalar/string.md) | A unique identifier for the client performing the mutation. |
| `errors` | [`[Error!]!`](../object/error.md) | Errors encountered during execution of the mutation. |
| `storageFolder` | [`StorageFolder`](../object/storagefolder.md) | The created folder. |
