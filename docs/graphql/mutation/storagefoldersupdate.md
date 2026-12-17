---
title: storageFoldersUpdate
---

Rename a folder or move it to another parent folder.

## Arguments

| Name | Type | Description |
|------|------|-------------|
| `clientMutationId` | [`String`](../scalar/string.md) | A unique identifier for the client performing the mutation. |
| `id` | [`StorageFolderID!`](../scalar/storagefolderid.md) | GlobalID of the folder to update. |
| `name` | [`String`](../scalar/string.md) | New name of the folder. |
| `parentId` | [`StorageFolderID`](../scalar/storagefolderid.md) | New parent folder. Pass null to move the folder to the root. |

## Fields

| Name | Type | Description |
|------|------|-------------|
| `clientMutationId` | [`String`](../scalar/string.md) | A unique identifier for the client performing the mutation. |
| `errors` | [`[Error!]!`](../object/error.md) | Errors encountered during execution of the mutation. |
| `storageFolder` | [`StorageFolder`](../object/storagefolder.md) | The updated folder. |
