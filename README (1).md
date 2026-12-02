# Sistema de Gerenciamento de Concessionária

Sistema de gerenciamento de uma concessionária desenvolvido em **Bash**, com interface interativa no terminal por meio do **Dialog** e armazenamento dos dados no **Redis**.

O projeto também inclui o script `setup_docker.sh`, responsável por preparar o ambiente Docker e iniciar os serviços de banco de dados utilizados no ambiente Banco de Dados II: **MongoDB 7, Redis 7 e Cassandra 4.1**.

## Funcionalidades do sistema

### Marcas
- Cadastrar marcas com código e nome.
- Consultar marcas cadastradas e os modelos associados.

### Modelos
- Cadastrar modelos vinculados a uma marca existente.
- Consultar modelos, suas marcas e a quantidade de veículos cadastrados.

### Veículos
- Cadastrar veículos vinculados a um modelo e a uma marca.
- Registrar chassi, placa, cor, ano de fabricação e quilometragem.
- Consultar o catálogo de veículos e identificar se estão disponíveis ou vendidos.
- Alterar placa, cor, ano de fabricação e quilometragem.
- Excluir veículos que ainda não possuam vendas registradas.

### Compradores
- Cadastrar compradores com CPF, nome e estado civil.
- Registrar os dados do cônjuge para compradores casados ou em união estável.
- Consultar compradores e a quantidade de compras realizadas.

### Corretores
- Cadastrar corretores com matrícula, nome e data de admissão.
- Consultar corretores e a quantidade de vendas realizadas.

### Vendas
- Registrar a venda de um veículo disponível.
- Relacionar a venda a um comprador e a um corretor.
- Informar data, valor da venda e comissão.
- Cadastrar um comprador durante o processo de venda, caso ainda não esteja registrado.
- Consultar o histórico de vendas e os dados relacionados.

## Tecnologias utilizadas

| Tecnologia | Utilização |
|---|---|
| Bash | Linguagem utilizada nos scripts e na lógica do sistema |
| Dialog | Criação de menus, formulários e mensagens no terminal |
| Redis 7 | Armazenamento dos dados da concessionária |
| Docker | Execução dos serviços de banco de dados em containers |
| Docker Compose | Definição e inicialização dos containers |
| MongoDB 7 | Serviço de banco de dados disponibilizado pelo ambiente |
| Cassandra 4.1 | Serviço de banco de dados disponibilizado pelo ambiente |

> **Importante:** o sistema da concessionária apresentado neste projeto utiliza o Redis. MongoDB e Cassandra são iniciados pelo ambiente Docker, mas não são utilizados diretamente pelo script `concessionaria.sh`.

## Estrutura dos arquivos

```text
.
├── concessionaria.sh
├── setup_docker.sh
└── README.md
```

- `concessionaria.sh`: aplicação de gerenciamento da concessionária.
- `setup_docker.sh`: script de instalação e configuração do Docker e dos serviços de banco de dados.
- `README.md`: documentação do projeto.

## Pré-requisitos

- Sistema Linux baseado em Debian/Ubuntu, com `apt-get` e `systemd`.
- Permissão de administrador (`sudo`) para executar a configuração do Docker.
- Bash.
- Conexão com a internet durante a instalação.
- Dialog instalado para utilizar a interface do sistema.

O script `setup_docker.sh` instala o Docker e configura os containers. O programa da concessionária também precisa do comando `dialog`, que não é instalado pelo script de configuração Docker.

## Configuração do ambiente Docker

O script `setup_docker.sh` automatiza a preparação do ambiente.

### 1. Dar permissão de execução

Na pasta do projeto, execute:

```bash
chmod +x setup_docker.sh
```

### 2. Executar a configuração

```bash
sudo ./setup_docker.sh
```

O script realiza as seguintes operações:

1. Limpa o cache do APT e executa uma limpeza de recursos Docker não utilizados.
2. Remove pacotes de instalação anteriores do Docker, quando encontrados.
3. Atualiza os pacotes e instala `curl` e `ca-certificates`.
4. Instala o Docker pelo script oficial e habilita o serviço.
5. Cria o diretório `/opt/banco2`.
6. Gera o arquivo `docker-compose.yml` nesse diretório.
7. Inicia os containers dos bancos de dados.
8. Cria comandos de acesso para os serviços.
9. Executa verificações iniciais para conferir se os serviços respondem.

### 3. Serviços iniciados

| Serviço | Container | Porta |
|---|---|---:|
| MongoDB 7 | `mongodb_banco2` | `27017` |
| Redis 7 | `redis_banco2` | `6379` |
| Cassandra 4.1 | `cassandra_banco2` | `9042` |

Os dados dos serviços são armazenados em volumes Docker persistentes:

- `mongodb_data`
- `mongodb_config`
- `redis_data`
- `cassandra_data`

O Redis é iniciado com persistência AOF habilitada (`--appendonly yes`).

### 4. Comandos disponíveis

Após a configuração, o script cria atalhos para acessar os bancos:

```bash
mongosh
redis-cli
cqlsh
```

Para verificar o estado dos containers:

```bash
cd /opt/banco2
docker compose ps
```

Para consultar os logs de um serviço, por exemplo:

```bash
cd /opt/banco2
docker compose logs redis
```

O Cassandra pode levar alguns minutos para concluir a inicialização. Se a primeira verificação indicar que ele ainda está iniciando, aguarde e consulte novamente.

## Executar o sistema da concessionária

Depois de iniciar o ambiente Docker, instale o Dialog caso ainda não esteja disponível:

```bash
sudo apt-get update
sudo apt-get install -y dialog
```

Dê permissão de execução ao programa:

```bash
chmod +x concessionaria.sh
```

Execute:

```bash
./concessionaria.sh
```

O programa verifica se o Redis está respondendo ao comando `PING` e se o Dialog está instalado. Se alguma dessas verificações falhar, a execução será encerrada com uma mensagem de erro.

Como o `setup_docker.sh` cria o comando `redis-cli` para executar a ferramenta dentro do container `redis_banco2`, a aplicação pode utilizar esse atalho para acessar o Redis.

## Organização dos dados no Redis

Os registros são armazenados em hashes e conjuntos (*sets*) do Redis.

| Registro | Chave dos dados | Conjunto de índice |
|---|---|---|
| Marca | `marca:<codigo>` | `marcas` |
| Modelo | `modelo:<codigo>` | `modelos` |
| Veículo | `veiculo:<chassi>` | `veiculos` |
| Comprador | `comprador:<cpf>` | `compradores` |
| Corretor | `corretor:<matricula>` | `corretores` |
| Venda | `venda:<id>` | `vendas` |

O sistema também mantém conjuntos auxiliares para relacionar modelos às marcas, veículos aos modelos e vendas aos veículos, compradores e corretores.

O identificador das vendas é gerado automaticamente pelo contador `vendas:contador`.

## Validações implementadas

O sistema realiza validações para reduzir erros nos cadastros e nas operações:

- Códigos e matrículas aceitam letras, números, hífen e sublinhado.
- CPF deve conter 11 dígitos e passar pela validação dos dígitos verificadores.
- Placas são normalizadas para letras maiúsculas e sem hífen, e validadas conforme o padrão antigo ou Mercosul.
- Datas devem estar no formato `DD/MM/AAAA` e representar uma data válida.
- O ano de fabricação deve estar entre 1886 e 2100.
- Ano, quilometragem, valor da venda e comissão devem ser números inteiros.
- Não é permitido cadastrar uma placa já utilizada por outro veículo.
- Não é permitido vender novamente um veículo que já tenha venda registrada.
- Não é permitido excluir um veículo que possua venda registrada.
- A comissão não pode ser maior que o valor da venda.

## Atenção antes de executar o setup

O `setup_docker.sh` contém comandos que alteram o ambiente da máquina:

- Remove instalações anteriores de pacotes Docker específicos.
- Executa `docker system prune -a -f`, que remove recursos Docker não utilizados, incluindo imagens não utilizadas e cache de build.
- Instala o Docker e habilita seu serviço.
- Cria ou substitui `/opt/banco2/docker-compose.yml` e os atalhos em `/usr/local/bin`.

Antes de executá-lo em uma máquina que já utiliza Docker, confira os recursos existentes e faça os backups necessários. O comando `docker system prune -a -f` não utiliza a opção `--volumes`, mas ainda pode remover imagens necessárias a outros projetos.

## Observações

- O ambiente Docker foi configurado para Linux com `apt-get` e `systemd`; outros sistemas podem exigir adaptações.
- Os containers são configurados com a política de reinicialização `unless-stopped`.
- Encerrar a aplicação não apaga os dados armazenados no Redis.
- Os volumes Docker preservam os dados dos bancos entre reinicializações dos containers, mas não substituem uma estratégia de backup.
- O programa recebe valores de venda e comissão como números inteiros, sem casas decimais.
- A aplicação é executada no terminal e depende do Dialog para apresentar sua interface.

## Encerramento

Para sair da aplicação, selecione **“Encerrar sistema”** no menu principal. Os containers dos bancos de dados continuam em execução.

Para parar os serviços Docker:

```bash
cd /opt/banco2
docker compose down
```

Esse comando para e remove os containers e a rede do projeto, mas mantém os volumes nomeados. Para iniciar novamente:

```bash
cd /opt/banco2
docker compose up -d
```
