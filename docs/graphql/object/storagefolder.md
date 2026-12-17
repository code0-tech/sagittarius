---
title: StorageFolder
---

A folder of a project file tree

## Fields without arguments

| Name | Type | Description |
|------|------|-------------|
| `ancestors` | [`[StorageFolder!]!`](../object/storagefolder.md) | The folders from the root down to this folder (excluding it) |
| `createdAt` | [`Time!`](../scalar/time.md) | Time when this StorageFolder was created |
| `id` | [`StorageFolderID!`](../scalar/storagefolderid.md) | Global ID of this StorageFolder |
| `name` | [`String!`](../scalar/string.md) | Name of the folder |
| `parent` | [`StorageFolder`](../object/storagefolder.md) | The folder containing this folder, null in the root |
| `path` | [`String!`](../scalar/string.md) | Absolute path of the folder within the project, e.g. /a/b |
| `project` | [`NamespaceProject!`](../object/namespaceproject.md) | The project that owns the folder |
| `storageFolders` | [`StorageFolderConnection!`](../object/storagefolderconnection.md) | Direct subfolders |
| `storageObjects` | [`StorageObjectConnection!`](../object/storageobjectconnection.md) | Files directly in this folder |
| `updatedAt` | [`Time!`](../scalar/time.md) | Time when this StorageFolder was last updated |
| `userAbilities` | [`StorageFolderUserAbilities!`](../object/storagefolderuserabilities.md) | Abilities for the current user on this StorageFolder |
