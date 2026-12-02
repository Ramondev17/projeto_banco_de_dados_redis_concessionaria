#!/bin/bash

REDIS="redis-cli"



# Verificar conexao com Redis
if ! $REDIS ping > /dev/null 2>&1; then
    echo "Erro: Redis nao esta funcionando!"
    exit 1
fi

if ! command -v dialog > /dev/null 2>&1; then
    echo "Erro: Dialog nao esta instalado!"
    exit 1
fi


mensagem() {
    dialog --title "AUTO CENTER" --msgbox "$1" 10 55
}


# $1 = texto da pergunta | $2 = valor inicial (opcional)
ler() {
    local R

    R=$(dialog --title "AUTO CENTER" \
    --inputbox "$1" 10 55 "$2" 3>&1 1>&2 2>&3) || return

    # remove espacos do inicio e do fim (texto so com espacos vira vazio)
    R="${R#"${R%%[![:space:]]*}"}"
    R="${R%"${R##*[![:space:]]}"}"

    echo "$R"
}


# Validar numero inteiro
validar_numero() {
    [[ "$1" =~ ^(0|[1-9][0-9]{0,11})$ ]]
}


# Codigos / chassis / matricula
validar_codigo() {
    [[ "$1" =~ ^[A-Za-z0-9_-]+$ ]]
}


validar_cpf() {
    local CPF="$1" I SOMA RESTO D1 D2

    [[ "$CPF" =~ ^[0-9]{11}$ ]] || return 1

    [[ -z "${CPF//${CPF:0:1}/}" ]] && return 1

    SOMA=0
    for I in {0..8}; do
        SOMA=$(( SOMA + ${CPF:I:1} * (10 - I) ))
    done
    RESTO=$(( SOMA * 10 % 11 ))
    (( RESTO == 10 )) && RESTO=0
    D1=$RESTO

    SOMA=0
    for I in {0..9}; do
        SOMA=$(( SOMA + ${CPF:I:1} * (11 - I) ))
    done
    RESTO=$(( SOMA * 10 % 11 ))
    (( RESTO == 10 )) && RESTO=0
    D2=$RESTO

    [[ "${CPF:9:1}" == "$D1" && "${CPF:10:1}" == "$D2" ]]
}



# Data no formato DD/MM/AAAA
validar_data() {
    [[ "$1" =~ ^([0-9]{2})/([0-9]{2})/([0-9]{4})$ ]] || return 1

    local D="${BASH_REMATCH[1]}" M="${BASH_REMATCH[2]}" A="${BASH_REMATCH[3]}"

    [[ "$(date -d "$A-$M-$D" +%d/%m/%Y 2>/dev/null)" == "$1" ]]
}


# Placa ja normalizada (maiuscula, sem hifen): ABC1D23 ou ABC1234
validar_placa() {
    [[ "$1" =~ ^[A-Z]{3}[0-9][A-Z0-9][0-9]{2}$ ]]
}

placa_em_uso() {
    local CH

    for CH in $($REDIS --raw SMEMBERS veiculos)
    do
        [[ "$CH" == "$2" ]] && continue

        if [[ "$($REDIS HGET "veiculo:$CH" placa)" == "$1" ]]; then
            return 0
        fi
    done

    return 1
}

formatar_cpf() {
    local C="$1"

    if [[ ${#C} -eq 11 ]]; then
        echo "${C:0:3}.${C:3:3}.${C:6:3}-${C:9:2}"
    else
        echo "$C"
    fi
}


# Verificar existencia (conjuntos de indice)
existe_em() {
    [[ $($REDIS SISMEMBER "$1" "$2") -eq 1 ]]
}

existe_marca()     { existe_em marcas "$1"; }
existe_modelo()    { existe_em modelos "$1"; }
existe()           { existe_em veiculos "$1"; }
existe_comprador() { existe_em compradores "$1"; }
existe_corretor()  { existe_em corretores "$1"; }


# Le um CPF e deixa o resultado (so numeros) em CPF_LIDO
ler_cpf() {
    local V

    V=$(ler "$1") || return 1
    V="${V//[^0-9]/}"

    if [[ -z "$V" ]] || ! validar_cpf "$V"; then
        mensagem "CPF invalido!"
        return 1
    fi

    CPF_LIDO="$V"
}


# Preenche MARCA e MODELO a partir do chassis (veiculo -> modelo -> marca)
buscar_marca_modelo() {
    local COD_MODELO COD_MARCA

    COD_MODELO=$($REDIS HGET "veiculo:$1" cod_modelo)
    COD_MARCA=$($REDIS HGET "modelo:$COD_MODELO" cod_marca)

    MODELO=$($REDIS HGET "modelo:$COD_MODELO" nome_modelo)
    MARCA=$($REDIS HGET "marca:$COD_MARCA" nome_marca)
}


# Menu com os itens de um conjunto; a chave escolhida fica em ESCOLHIDO
#   $1 = titulo | $2 = conjunto | $3 = prefixo da chave | $4 = campo exibido
#   $5 = "disponiveis" (opcional: so veiculos ainda nao vendidos)
escolher() {
    local TITULO="$1" CONJUNTO="$2" PREFIXO="$3" CAMPO="$4" CHAVE DESC
    local ITENS=()

    for CHAVE in $($REDIS --raw SORT "$CONJUNTO" ALPHA)
    do
        if [[ "$5" == "disponiveis" ]] &&
           [[ $($REDIS SCARD "$PREFIXO:$CHAVE:vendas") -gt 0 ]]; then
            continue
        fi

        DESC=$($REDIS HGET "$PREFIXO:$CHAVE" "$CAMPO")
        ITENS+=("$CHAVE" "$DESC")
    done

    if (( ${#ITENS[@]} == 0 )); then
        mensagem "Nenhum registro disponivel!\n\nCadastre antes de continuar."
        return 1
    fi

    ESCOLHIDO=$(dialog --title "AUTO CENTER" \
        --menu "$TITULO" 20 60 10 "${ITENS[@]}" \
        3>&1 1>&2 2>&3) || return 1
}


# $1 = titulo | $2 = texto | $3 = mensagem quando nao houver registros
mostrar_lista() {
    if [[ -z "$2" ]]; then
        mensagem "$3"
    else
        dialog --title "$1" --msgbox "$2" 25 65
    fi
}



# ===========================================================================
# MARCA
# ===========================================================================

cadastrar_marca() {
    local COD NOME

    COD=$(ler "Digite o codigo da marca:") || return

    if ! validar_codigo "$COD"; then
        mensagem "Codigo invalido!"
        return
    fi

    if existe_marca "$COD"; then
        mensagem "Este codigo ja esta cadastrado!"
        return
    fi

    NOME=$(ler "Digite o nome da marca:") || return

    if [[ -z "$NOME" ]]; then
        mensagem "Preencha todos os campos!"
        return
    fi

    $REDIS HSET "marca:$COD" \
        cod_marca "$COD" \
        nome_marca "$NOME"

    $REDIS SADD marcas "$COD"

    mensagem "Marca cadastrada com sucesso!"
}


visualizar_marcas() {
    local TEXTO="" COD M MODELOS

    for COD in $($REDIS --raw SORT marcas ALPHA)
    do
        MODELOS=""

        for M in $($REDIS --raw SORT "marca:$COD:modelos" ALPHA)
        do
            MODELOS+="$($REDIS HGET "modelo:$M" nome_modelo), "
        done

        MODELOS="${MODELOS%, }"

        TEXTO+="Codigo: $COD\n"
        TEXTO+="Marca: $($REDIS HGET "marca:$COD" nome_marca)\n"
        TEXTO+="Modelos: ${MODELOS:-nenhum}\n"
        TEXTO+="------------------------------\n"
    done

    mostrar_lista "MARCAS" "$TEXTO" "Nenhuma marca cadastrada!"
}



# ===========================================================================
# MODELO (pertence a uma marca)
# ===========================================================================

cadastrar_modelo() {
    local MARCA_COD COD NOME

    escolher "Selecione a marca do modelo:" marcas marca nome_marca || return
    MARCA_COD="$ESCOLHIDO"

    COD=$(ler "Digite o codigo do modelo:") || return

    if ! validar_codigo "$COD"; then
        mensagem "Codigo invalido!"
        return
    fi

    if existe_modelo "$COD"; then
        mensagem "Este codigo ja esta cadastrado!"
        return
    fi

    NOME=$(ler "Digite o nome do modelo:") || return

    if [[ -z "$NOME" ]]; then
        mensagem "Preencha todos os campos!"
        return
    fi

    $REDIS HSET "modelo:$COD" \
        cod_modelo "$COD" \
        nome_modelo "$NOME" \
        cod_marca "$MARCA_COD"

    $REDIS SADD modelos "$COD"
    $REDIS SADD "marca:$MARCA_COD:modelos" "$COD"

    mensagem "Modelo cadastrado com sucesso!"
}


visualizar_modelos() {
    local TEXTO="" COD COD_MARCA

    for COD in $($REDIS --raw SORT modelos ALPHA)
    do
        COD_MARCA=$($REDIS HGET "modelo:$COD" cod_marca)

        TEXTO+="Codigo: $COD\n"
        TEXTO+="Modelo: $($REDIS HGET "modelo:$COD" nome_modelo)\n"
        TEXTO+="Marca: $($REDIS HGET "marca:$COD_MARCA" nome_marca)\n"
        TEXTO+="Veiculos cadastrados: $($REDIS SCARD "modelo:$COD:veiculos")\n"
        TEXTO+="------------------------------\n"
    done

    mostrar_lista "MODELOS" "$TEXTO" "Nenhum modelo cadastrado!"
}



# ===========================================================================
# VEICULO (pertence a um modelo, que pertence a uma marca)
# ===========================================================================

cadastrar_veiculo() {
    local MARCA_COD MODELO_COD CH PLACA COR ANO KM

    escolher "Selecione a marca:" marcas marca nome_marca || return
    MARCA_COD="$ESCOLHIDO"

    escolher "Selecione o modelo:" "marca:$MARCA_COD:modelos" modelo nome_modelo || return
    MODELO_COD="$ESCOLHIDO"

    CH=$(ler "Digite o chassis do veiculo:") || return

    if ! validar_codigo "$CH"; then
        mensagem "Chassis invalido!"
        return
    fi

   

    if existe "$CH"; then
        mensagem "Este chassis ja esta cadastrado!"
        return
    fi

    PLACA=$(ler "Digite a placa:") || return
    COR=$(ler "Digite a cor:") || return
    ANO=$(ler "Digite o ano de fabricacao:") || return
    KM=$(ler "Digite a quilometragem:") || return

    PLACA="${PLACA^^}"
    PLACA="${PLACA//-/}"

    if [[ -z "$COR" ]]; then
        mensagem "Preencha todos os campos!"
        return
    fi


        if ! validar_placa "$PLACA"; then
        mensagem "Placa invalida!"
        return
    fi

    if placa_em_uso "$PLACA"; then
        mensagem "Esta placa ja esta cadastrada em outro veiculo!"
        return
    fi

    if ! validar_numero "$ANO" ||
       ! validar_numero "$KM"; then
        mensagem "Digite somente numeros validos!"
        return
    fi

    if (( ANO < 1886 || ANO > 2100 )); then
        mensagem "Ano invalido!"
        return
    fi

    $REDIS HSET "veiculo:$CH" \
        chassis_veiculo "$CH" \
        placa "$PLACA" \
        cor "$COR" \
        ano_fabricacao "$ANO" \
        quilometragem "$KM" \
        cod_modelo "$MODELO_COD"

    $REDIS SADD veiculos "$CH"
    $REDIS SADD "modelo:$MODELO_COD:veiculos" "$CH"

    mensagem "Veiculo cadastrado com sucesso!"
}


visualizar_veiculos() {
    local TEXTO="" CH MARCA MODELO SITUACAO

    for CH in $($REDIS --raw SORT veiculos ALPHA)
    do
        buscar_marca_modelo "$CH"

        if [[ $($REDIS SCARD "veiculo:$CH:vendas") -gt 0 ]]; then
            SITUACAO="Vendido"
        else
            SITUACAO="Disponivel"
        fi

        TEXTO+="Chassis: $CH\n"
        TEXTO+="Carro: $MARCA $MODELO\n"
        TEXTO+="Placa: $($REDIS HGET "veiculo:$CH" placa)\n"
        TEXTO+="Cor: $($REDIS HGET "veiculo:$CH" cor)\n"
        TEXTO+="Ano: $($REDIS HGET "veiculo:$CH" ano_fabricacao)\n"
        TEXTO+="Quilometragem: $($REDIS HGET "veiculo:$CH" quilometragem) km\n"
        TEXTO+="Situacao: $SITUACAO\n"
        TEXTO+="------------------------------\n"
    done

    mostrar_lista "CATALOGO DE VEICULOS" "$TEXTO" "Nenhum veiculo cadastrado!"
}


editar_veiculo() {
    local ID OP VALOR CAMPO

    escolher "Selecione o veiculo (placa):" veiculos veiculo placa || return
    ID="$ESCOLHIDO"

    while true
    do
        OP=$(dialog --title "MODIFICAR CADASTRO" \
        --menu "Selecione o dado que deseja modificar:" 15 55 5 \
        1 "Placa" \
        2 "Cor" \
        3 "Ano de fabricacao" \
        4 "Quilometragem" \
        0 "Retornar" \
        3>&1 1>&2 2>&3) || return

        case $OP in
            1)
                VALOR=$(ler "Nova placa:") || continue

                VALOR="${VALOR^^}"
                VALOR="${VALOR//-/}"

                if ! validar_placa "$VALOR"; then
                    mensagem "Placa invalida!"
                    continue
                fi

                                if placa_em_uso "$VALOR" "$ID"; then
                    mensagem "Esta placa ja esta cadastrada em outro veiculo!"
                    continue
                fi

                CAMPO="placa"
                ;;
            2)
                VALOR=$(ler "Nova cor:") || continue
                CAMPO="cor"
                ;;
            3)
                VALOR=$(ler "Novo ano:") || continue

                if ! validar_numero "$VALOR" ||
                   (( VALOR < 1886 || VALOR > 2100 )); then
                    mensagem "Ano invalido!"
                    continue
                fi

                CAMPO="ano_fabricacao"
                ;;
            4)
                VALOR=$(ler "Nova quilometragem:") || continue

                if ! validar_numero "$VALOR"; then
                    mensagem "Quilometragem invalida!"
                    continue
                fi

                CAMPO="quilometragem"
                ;;
            0)
                return
                ;;
        esac

        if [[ -z "$VALOR" ]]; then
            mensagem "O campo nao pode ficar vazio!"
            continue
        fi

        $REDIS HSET "veiculo:$ID" "$CAMPO" "$VALOR"

        mensagem "Cadastro modificado com sucesso!"
    done
}


excluir_veiculo() {
    local ID COD_MODELO MARCA MODELO

    escolher "Selecione o veiculo que deseja remover (placa):" veiculos veiculo placa || return
    ID="$ESCOLHIDO"

    if [[ $($REDIS SCARD "veiculo:$ID:vendas") -gt 0 ]]; then
        mensagem "Este veiculo possui venda registrada\ne nao pode ser removido!"
        return
    fi

    buscar_marca_modelo "$ID"

    dialog --yesno \
    "Deseja remover $MARCA $MODELO do cadastro?" 10 55

    if [[ $? -eq 0 ]]; then
        COD_MODELO=$($REDIS HGET "veiculo:$ID" cod_modelo)

        $REDIS DEL "veiculo:$ID"
        $REDIS SREM veiculos "$ID"
        $REDIS SREM "modelo:$COD_MODELO:veiculos" "$ID"

        mensagem "Veiculo removido com sucesso!"
    fi
}



# ===========================================================================
# COMPRADOR
# ===========================================================================

# $1 = CPF ja informado (opcional, usado na venda)
cadastrar_comprador() {
    local CPF NOME OP ESTADO NOME_CONJ CPF_CONJ

    if [[ -n "$1" ]]; then
        CPF="$1"
    else
        ler_cpf "Digite o CPF do comprador (somente numeros):" || return 1
        CPF="$CPF_LIDO"
    fi

    if existe_comprador "$CPF"; then
        mensagem "Este CPF ja esta cadastrado!"
        return 1
    fi

    NOME=$(ler "Digite o nome do comprador:") || return 1

    if [[ -z "$NOME" ]]; then
        mensagem "Preencha todos os campos!"
        return 1
    fi

    OP=$(dialog --title "AUTO CENTER" \
    --menu "Selecione o estado civil:" 15 55 5 \
    1 "Solteiro(a)" \
    2 "Casado(a)" \
    3 "Divorciado(a)" \
    4 "Viuvo(a)" \
    5 "Uniao estavel" \
    3>&1 1>&2 2>&3) || return 1

    case $OP in
        1) ESTADO="Solteiro(a)" ;;
        2) ESTADO="Casado(a)" ;;
        3) ESTADO="Divorciado(a)" ;;
        4) ESTADO="Viuvo(a)" ;;
        5) ESTADO="Uniao estavel" ;;
    esac

    NOME_CONJ=""
    CPF_CONJ=""

    # Conjuge so para casado(a) ou uniao estavel
    if [[ "$OP" == "2" || "$OP" == "5" ]]; then
        NOME_CONJ=$(ler "Digite o nome do conjuge:") || return 1

        if [[ -z "$NOME_CONJ" ]]; then
            mensagem "Preencha todos os campos!"
            return 1
        fi

        ler_cpf "Digite o CPF do conjuge (somente numeros):" || return 1
        CPF_CONJ="$CPF_LIDO"

        if [[ "$CPF_CONJ" == "$CPF" ]]; then
            mensagem "O CPF do conjuge nao pode ser\nigual ao do comprador!"
            return 1
        fi
    fi

    $REDIS HSET "comprador:$CPF" \
        cpf_comprador "$CPF" \
        nome_comprador "$NOME" \
        estado_civil "$ESTADO" \
        nome_conjuge "$NOME_CONJ" \
        cpf_conjuge "$CPF_CONJ"

    $REDIS SADD compradores "$CPF"

    mensagem "Comprador cadastrado com sucesso!"
    return 0
}


visualizar_compradores() {
    local TEXTO="" CPF NOME_CONJ

    for CPF in $($REDIS --raw SORT compradores ALPHA)
    do
        NOME_CONJ=$($REDIS HGET "comprador:$CPF" nome_conjuge)

        TEXTO+="CPF: $(formatar_cpf "$CPF")\n"
        TEXTO+="Nome: $($REDIS HGET "comprador:$CPF" nome_comprador)\n"
        TEXTO+="Estado civil: $($REDIS HGET "comprador:$CPF" estado_civil)\n"

        if [[ -n "$NOME_CONJ" ]]; then
            TEXTO+="Conjuge: $NOME_CONJ\n"
            TEXTO+="CPF do conjuge: $(formatar_cpf "$($REDIS HGET "comprador:$CPF" cpf_conjuge)")\n"
        fi

        TEXTO+="Compras realizadas: $($REDIS SCARD "comprador:$CPF:vendas")\n"
        TEXTO+="------------------------------\n"
    done

    mostrar_lista "COMPRADORES" "$TEXTO" "Nenhum comprador cadastrado!"
}



# ===========================================================================
# CORRETOR
# ===========================================================================

cadastrar_corretor() {
    local MAT NOME DATA

    MAT=$(ler "Digite a matricula do corretor:") || return

    if ! validar_codigo "$MAT"; then
        mensagem "Matricula invalida!"
        return
    fi

    if existe_corretor "$MAT"; then
        mensagem "Esta matricula ja esta cadastrada!"
        return
    fi

    NOME=$(ler "Digite o nome do corretor:") || return
    DATA=$(ler "Digite a data de admissao (DD/MM/AAAA):") || return

    if [[ -z "$NOME" ]]; then
        mensagem "Preencha todos os campos!"
        return
    fi

    if ! validar_data "$DATA"; then
        mensagem "Data invalida! Use DD/MM/AAAA."
        return
    fi

    $REDIS HSET "corretor:$MAT" \
        matricula_corretor "$MAT" \
        nome "$NOME" \
        data_admissao "$DATA"

    $REDIS SADD corretores "$MAT"

    mensagem "Corretor cadastrado com sucesso!"
}


visualizar_corretores() {
    local TEXTO="" MAT

    for MAT in $($REDIS --raw SORT corretores ALPHA)
    do
        TEXTO+="Matricula: $MAT\n"
        TEXTO+="Nome: $($REDIS HGET "corretor:$MAT" nome)\n"
        TEXTO+="Data de admissao: $($REDIS HGET "corretor:$MAT" data_admissao)\n"
        TEXTO+="Vendas realizadas: $($REDIS SCARD "corretor:$MAT:vendas")\n"
        TEXTO+="------------------------------\n"
    done

    mostrar_lista "CORRETORES" "$TEXTO" "Nenhum corretor cadastrado!"
}



# ===========================================================================
# VENDA (liga Veiculo + Comprador + Corretor)
# ===========================================================================

vender() {
    local CH CPF NOME MAT NOME_COR DATA VALOR COMISSAO VENDA_ID MARCA MODELO

    # Veiculo (somente os que ainda nao foram vendidos)
    escolher "Selecione o veiculo vendido (placa):" veiculos veiculo placa disponiveis || return
    CH="$ESCOLHIDO"

    # Comprador (cadastra na hora se ainda nao existir)
    ler_cpf "Digite o CPF do comprador (somente numeros):" || return
    CPF="$CPF_LIDO"

    if ! existe_comprador "$CPF"; then
        dialog --yesno "Comprador nao cadastrado.\n\nDeseja cadastrar agora?" 10 55 || return
        cadastrar_comprador "$CPF" || return
    fi

    NOME=$($REDIS HGET "comprador:$CPF" nome_comprador)

    # Corretor
    escolher "Selecione o corretor responsavel:" corretores corretor nome || return
    MAT="$ESCOLHIDO"
    NOME_COR=$($REDIS HGET "corretor:$MAT" nome)

    # Dados da venda
   DATA=$(ler "Digite a data da venda (DD/MM/AAAA):") || return

    if ! validar_data "$DATA"; then
        mensagem "Data invalida! Use DD/MM/AAAA."
        return
    fi

    VALOR=$(ler "Digite o valor da venda em reais (somente numeros):") || return
    COMISSAO=$(ler "Digite o valor da comissao em reais (somente numeros):") || return

    if ! validar_numero "$VALOR" ||
       ! validar_numero "$COMISSAO"; then
        mensagem "Digite somente numeros validos!"
        return
    fi

    if (( VALOR <= 0 )); then
        mensagem "Valor da venda invalido!"
        return
    fi

    if (( COMISSAO > VALOR )); then
        mensagem "A comissao nao pode ser maior\nque o valor da venda!"
        return
    fi

    buscar_marca_modelo "$CH"

    dialog --yesno \
    "Confirmar comercializacao?\n\nCarro: $MARCA $MODELO\nChassis: $CH\n\nComprador: $NOME\nCPF: $(formatar_cpf "$CPF")\nCorretor: $NOME_COR\n\nData: $DATA\nValor: R$ $VALOR\nComissao: R$ $COMISSAO" \
    20 55

    if [[ $? -ne 0 ]]; then
        return
    fi

    VENDA_ID=$($REDIS INCR vendas:contador)

    $REDIS HSET "venda:$VENDA_ID" \
        id_venda "$VENDA_ID" \
        data_venda "$DATA" \
        valor_venda "$VALOR" \
        valor_comissao "$COMISSAO" \
        chassis_veiculo "$CH" \
        cpf_comprador "$CPF" \
        matricula_corretor "$MAT"

    $REDIS SADD vendas "$VENDA_ID"
    $REDIS SADD "veiculo:$CH:vendas" "$VENDA_ID"
    $REDIS SADD "comprador:$CPF:vendas" "$VENDA_ID"
    $REDIS SADD "corretor:$MAT:vendas" "$VENDA_ID"

    mensagem "Comercializacao registrada!\n\nCodigo da venda: $VENDA_ID\nComprador: $NOME\nValor: R$ $VALOR"
}


visualizar_vendas() {
    local TEXTO="" V CH CPF MAT MARCA MODELO

    for V in $($REDIS --raw SORT vendas)
    do
        CH=$($REDIS HGET "venda:$V" chassis_veiculo)
        CPF=$($REDIS HGET "venda:$V" cpf_comprador)
        MAT=$($REDIS HGET "venda:$V" matricula_corretor)

        buscar_marca_modelo "$CH"

        TEXTO+="Venda: $V\n"
        TEXTO+="Data: $($REDIS HGET "venda:$V" data_venda)\n"
        TEXTO+="Carro: $MARCA $MODELO\n"
        TEXTO+="Placa: $($REDIS HGET "veiculo:$CH" placa) | Chassis: $CH\n"
        TEXTO+="Comprador: $($REDIS HGET "comprador:$CPF" nome_comprador)\n"
        TEXTO+="CPF: $(formatar_cpf "$CPF")\n"
        TEXTO+="Corretor: $($REDIS HGET "corretor:$MAT" nome) (matricula $MAT)\n"
        TEXTO+="Valor: R$ $($REDIS HGET "venda:$V" valor_venda)\n"
        TEXTO+="Comissao: R$ $($REDIS HGET "venda:$V" valor_comissao)\n"
        TEXTO+="------------------------------\n"
    done

    mostrar_lista "VENDAS" "$TEXTO" "Nenhuma venda registrada!"
}



# ===========================================================================
# MENUS
# ===========================================================================

# $1 = titulo | $2 = funcao de cadastro | $3 = funcao de visualizacao
submenu() {
    local TITULO="$1" CAD="$2" VIS="$3" OP

    while true
    do
        OP=$(dialog --title "$TITULO" \
        --menu "Selecione uma operacao:" 13 55 3 \
        1 "Cadastrar" \
        2 "Visualizar" \
        0 "Retornar" \
        3>&1 1>&2 2>&3) || return

        case $OP in
            1) $CAD ;;
            2) $VIS ;;
            0) return ;;
        esac
    done
}


menu_veiculos() {
    local OP

    while true
    do
        OP=$(dialog --title "VEICULOS" \
        --menu "Selecione uma operacao:" 15 55 5 \
        1 "Cadastrar" \
        2 "Visualizar" \
        3 "Modificar cadastro" \
        4 "Remover" \
        0 "Retornar" \
        3>&1 1>&2 2>&3) || return

        case $OP in
            1) cadastrar_veiculo ;;
            2) visualizar_veiculos ;;
            3) editar_veiculo ;;
            4) excluir_veiculo ;;
            0) return ;;
        esac
    done
}


while true
do
    OPCAO=$(dialog --clear --title "AUTO CENTER - CONCESSIONARIA" \
    --menu "Selecione uma operacao:" 20 60 10 \
    1 "Marcas" \
    2 "Modelos" \
    3 "Veiculos" \
    4 "Compradores" \
    5 "Corretores" \
    6 "Comercializar veiculo" \
    7 "Visualizar vendas" \
    0 "Encerrar sistema" \
    3>&1 1>&2 2>&3) || break

    case $OPCAO in
        1) submenu "MARCAS" cadastrar_marca visualizar_marcas ;;
        2) submenu "MODELOS" cadastrar_modelo visualizar_modelos ;;
        3) menu_veiculos ;;
        4) submenu "COMPRADORES" cadastrar_comprador visualizar_compradores ;;
        5) submenu "CORRETORES" cadastrar_corretor visualizar_corretores ;;
        6) vender ;;
        7) visualizar_vendas ;;
        0) break ;;
    esac
done

clear
exit 0