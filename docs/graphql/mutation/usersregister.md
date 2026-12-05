---
title: usersRegister
---

Register a new user

## Arguments

| Name | Type | Description |
|------|------|-------------|
| `captcha` | [`CaptchaInput`](../input_object/captchainput.md) | The captcha challenge response |
| `clientMutationId` | [`String`](../scalar/string.md) | A unique identifier for the client performing the mutation. |
| `email` | [`String!`](../scalar/string.md) | Email of the user |
| `password` | [`String!`](../scalar/string.md) | Password of the user |
| `passwordRepeat` | [`String!`](../scalar/string.md) | The repeated password of the user to check for typos |
| `username` | [`String!`](../scalar/string.md) | Username of the user |

## Fields

| Name | Type | Description |
|------|------|-------------|
| `clientMutationId` | [`String`](../scalar/string.md) | A unique identifier for the client performing the mutation. |
| `errors` | [`[Error!]!`](../object/error.md) | Errors encountered during execution of the mutation. |
| `userSession` | [`UserSession`](../object/usersession.md) | The created users session |
