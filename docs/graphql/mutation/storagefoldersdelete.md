---
title: storageFoldersDelete
---

Delete a folder together with all folders and files inside it.

## Arguments

| Name | Type | Description |
|------|------|-------------|
| `clientMutationId` | [`String`](../scalar/string.md) | A unique identifier for the client performing the mutation. |
| `id` | [`StorageFolderID!`](../scalar/storagefolderid.md) | GlobalID of the folder to delete. |

## Fields

| Name | Type | Description |
|------|------|-------------|
| `clientMutationId` | [`String`](../scalar/string.md) | A unique identifier for the client performing the mutation. |
| `errors` | [`[Error!]!`](../object/error.md) | Errors encountered during execution of the mutation. |
| `storageFolder` | [`StorageFolder`](../object/storagefolder.md) | The deleted folder. |
