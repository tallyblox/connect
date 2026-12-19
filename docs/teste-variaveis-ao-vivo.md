# Roteiro de teste: variáveis ao vivo

Use um jogo de teste e a chave dele. Nunca salve a chave em arquivo do repositório.

## Script auxiliar (apague depois)

Crie um segundo `Script` em `ServerScriptService`. Ele imprime os valores sempre que a versão muda.

```lua
local ServerStorage = game:GetService("ServerStorage")
local ultima = nil
while task.wait(5) do
	local pasta = ServerStorage:FindFirstChild("TallyBloxConfig")
	local versao = pasta and pasta:GetAttribute("_version")
	if versao ~= ultima then
		ultima = versao
		print("[TESTE] versao", versao)
		for nome, valor in pairs(pasta and pasta:GetAttributes() or {}) do
			print("[TESTE]", nome, valor, type(valor))
		end
	end
end
```

## Parte A: antes de o painel e o servidor terem o recurso

| # | Faça | Esperado |
|---|---|---|
| 1 | Studio, `CONFIG_AO_VIVO = false`, Play por 2 minutos | Sem erro no Output, dados chegam ao painel, não existe `ServerStorage.TallyBloxConfig` |
| 2 | Troque para `true`, Play por 2 minutos | Igual ao passo 1 |

## Parte B: depois de banco, função e painel publicados

| # | Faça | Esperado |
|---|---|---|
| 3 | No painel, publique um número, um booleano `false` e um texto | Em cerca de 45s o Output mostra os três, com o tipo certo, e `_version` |
| 4 | Mude o número e publique, sem parar o Play | Novo valor no envio seguinte |
| 5 | Apague uma variável e publique | O atributo some |
| 6 | Volte para a versão anterior | Valores antigos voltam, com `_version` maior |
| 7 | Pare e dê Play de novo | A versão atual chega logo no início |
| 8 | Troque a chave por uma inválida | Aviso `chave recusada`, o jogo continua com os valores padrão |

## Parte C: servidor publicado (fora do Studio)

1. Publique o jogo de teste com `CONFIG_AO_VIVO = true`, `Allow HTTP Requests` e o script auxiliar.
2. Entre no jogo, abra o console com F9 e veja o log do **Server**.
3. Repita os passos 3 a 6 sem sair do servidor.
4. Saia e desligue o servidor. Confira no painel se o encerramento da sessão chegou.
