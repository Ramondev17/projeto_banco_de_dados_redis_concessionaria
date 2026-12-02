# Sistema de Gerenciamento de Concessionária

Sistema de gerenciamento de uma concessionária desenvolvido em **Bash**,
com interface interativa pelo terminal utilizando **Dialog** e
armazenamento de dados no **Redis**.

O programa permite cadastrar e consultar marcas, modelos, veículos,
compradores e corretores, além de registrar e consultar vendas de
veículos.

## Funcionalidades

### Marcas

-   Cadastrar marcas com código e nome.
-   Visualizar marcas cadastradas e os modelos associados.

### Modelos

-   Cadastrar modelos vinculados a uma marca existente.
-   Visualizar modelos, suas marcas e a quantidade de veículos
    cadastrados.

### Veículos

-   Cadastrar veículos vinculados a um modelo e, consequentemente, a uma
    marca.
-   Informar chassi, placa, cor, ano de fabricação e quilometragem.
-   Visualizar o catálogo de veículos e sua situação (disponível ou
    vendido).
-   Modificar placa, cor, ano de fabricação e quilometragem.
-   Remover veículos que ainda não possuam vendas registradas.

### Compradores

-   Cadastrar compradores com CPF, nome e estado civil.
-   Informar os dados do cônjuge quando o estado civil for casado(a) ou
    união estável.
-   Visualizar compradores e a quantidade de compras realizadas.

### Corretores

-   Cadastrar corretores com matrícula, nome e data de admissão.
-   Visualizar corretores e a quantidade de vendas realizadas.

### Vendas

-   Registrar a venda de um veículo disponível.
-   Associar a venda a um comprador e a um corretor.
-   Informar data, valor da venda e comissão.
-   Cadastrar um comprador durante o processo de venda, caso ainda não
    exista.
-   Visualizar o histórico de vendas com os dados relacionados.

## Tecnologias utilizadas

-   **Bash:** linguagem utilizada no desenvolvimento do sistema.
-   **Redis:** banco de dados em memória utilizado para armazenar os
    registros.
-   **Dialog:** ferramenta utilizada para criar menus, caixas de
    mensagem e formulários no terminal.

## Pré-requisitos

Antes de executar o programa, é necessário ter instalado:

-   Bash.
-   Redis Server.
-   Redis CLI (`redis-cli`).
-   Dialog.
-   GNU `date` (utilizado na validação de datas).

O serviço do Redis deve estar em execução antes de iniciar o sistema.

## Como executar

1.  Salve o arquivo do programa com o nome `concessionaria.sh`.

2.  Abra o terminal na pasta onde o arquivo está salvo.

3.  Dê permissão de execução:

    ``` bash
    chmod +x concessionaria.sh
    ```

4.  Inicie o serviço do Redis, caso ainda não esteja em execução. Em
    sistemas com `systemd`, por exemplo:

    ``` bash
    sudo systemctl start redis-server
    ```

5.  Execute o programa:

    ``` bash
    ./concessionaria.sh
    ```

Também é possível executá-lo diretamente pelo Bash:

``` bash
bash concessionaria.sh
```

Ao iniciar, o sistema verifica se o Redis responde ao comando `PING` e
se o Dialog está instalado. Caso alguma dessas verificações falhe, a
execução é encerrada com uma mensagem de erro.

## Organização dos dados no Redis

Os registros são armazenados utilizando hashes e conjuntos (*sets*) do
Redis. Entre as principais chaves utilizadas estão:

  Tipo de registro   Chave principal          Índice
  ------------------ ------------------------ ---------------
  Marcas             `marca:<codigo>`         `marcas`
  Modelos            `modelo:<codigo>`        `modelos`
  Veículos           `veiculo:<chassi>`       `veiculos`
  Compradores        `comprador:<cpf>`        `compradores`
  Corretores         `corretor:<matricula>`   `corretores`
  Vendas             `venda:<id>`             `vendas`

O sistema também utiliza conjuntos auxiliares para relacionar: - Modelos
às suas marcas. - Veículos aos seus modelos. - Vendas aos veículos,
compradores e corretores envolvidos.

O identificador das vendas é gerado automaticamente por meio do contador
`vendas:contador`.

## Validações implementadas

O programa realiza verificações para reduzir erros nos cadastros e nas
operações, incluindo:

-   Códigos e matrículas com caracteres alfanuméricos, hífen ou
    sublinhado.
-   CPF com 11 dígitos e validação dos dígitos verificadores.
-   Placas no padrão Mercosul ou no padrão antigo, armazenadas em letras
    maiúsculas e sem hífen.
-   Datas no formato `DD/MM/AAAA`.
-   Ano de fabricação dentro do intervalo aceito pelo programa (1886 a
    2100).
-   Valores numéricos inteiros para ano, quilometragem, valor da venda e
    comissão.
-   Impedimento de cadastrar uma placa já utilizada por outro veículo.
-   Impedimento de registrar a venda de um veículo que já foi vendido.
-   Impedimento de excluir veículos que possuam vendas registradas.

## Observações

-   O sistema utiliza a instância e o banco Redis configurados no
    ambiente em que o `redis-cli` é executado.
-   Os dados ficam armazenados no Redis; encerrar o programa não
    equivale a apagar os registros.
-   O código não implementa, por si só, rotinas de backup ou restauração
    do banco de dados.
-   Os valores de venda e comissão são recebidos como números inteiros,
    sem casas decimais.
-   O sistema é uma aplicação de terminal e depende do Dialog para
    exibir sua interface.

## Encerramento

Para sair do sistema, selecione **"Encerrar sistema"** no menu principal
ou feche o menu. O programa limpa a tela e finaliza a execução.
