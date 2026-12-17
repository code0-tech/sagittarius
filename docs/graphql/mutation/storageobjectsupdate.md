---
title: storageObjectsUpdate
---

Rename a stored file, move it to another folder or change its expiry.

## Arguments

| Name | Type | Description |
|------|------|-------------|
| `clientMutationId` | [`String`](../scalar/string.md) | A unique identifier for the client performing the mutation. |
| `expiresAt` | [`Time`](../scalar/time.md) | New expiry of the file. Pass null to keep it forever. |
| `fileName` | [`String`](../scalar/string.md) | New file name. |
| `folderId` | [`StorageFolderID`](../scalar/storagefolderid.md) | Folder to move the file to. Pass null to move it to the root. |
| `id` | [`StorageObjectID!`](../scalar/storageobjectid.md) | GlobalID of the storage object to update. |

## Fields

| Name | Type | Description |
|------|------|-------------|
| `clientMutationId` | [`String`](../scalar/string.md) | A unique identifier for the client performing the mutation. |
| `errors` | [`[Error!]!`](../object/error.md) | Errors encountered during execution of the mutation. |
| `storageObject` | [`StorageObject`](../object/storageobject.md) | The updated storage object. |
