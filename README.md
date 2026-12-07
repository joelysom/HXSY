# HXSY v15 ? pacote de testes

Distribuicao do `/root/hxsy` da VM, com os seis ELFs e as tabelas de conteudo atuais.
Preserva as adicoes compat?veis de classes 19/20/21, roupas, armas, montarias,
colecao, Eidolons e a base da classe 22 presentes nessa instalacao.
O laboratorio de protocolo do cliente IMPACT v18 e separado e nao integra este ZIP.

## Instalar

Debian/Ubuntu x86_64; validacao de release em Debian 11/PostgreSQL 13.
Reserve 4 GiB livres e ao menos 4 GiB de RAM para testes.
Baixe **HXSY.zip** e **instalador.sh** da mesma release privada e mantenha juntos:

```bash
sudo bash instalador.sh --ip=192.168.1.100
```

O script instala dependencias pelo apt, valida SHA256 e caminhos do ZIP,
extrai, configura IP/portas em INIs, ELFs e bancos, cria uma conta inicial e
inicia Ticket, Gateway, Login, Mission, World e Zone nessa ordem.
Os ELFs continuam com os patches de conteudo existentes; o instalador ajusta
somente os dois comparadores conhecidos de prefixo IPv4 do instalador anterior.
O checksum de origem de cada ELF esta no manifesto.

Pastas, papeis PostgreSQL e bancos preexistentes sao recusados. Nada e apagado.
Padroes: `/root/hxsy`, bancos `HXSY_Account`, `HXSY_Game`, `HXSY_Member`,
papel `hxsy_game`. Use `--dir`, `--db-prefix`, `--db-role` e `--port-offset`
para instalacoes adicionais. O instalador nao altera a rede da VM nem o firewall.
Banco, Ticket e comunicacao interna ficam em loopback; anuncie o IP alcan?avel
pelo cliente e encaminhe as portas externas se usar NAT.

Os executaveis antigos exigem suporte i386 e `vsyscall=emulate` no kernel.
Se faltar essa opcao, o script preserva o GRUB, prepara o ajuste e pede reboot
manual. Depois do reboot execute `./start --daemon`. Nao ha reboot automatico.

Credenciais geradas: `/root/hxsy/installer/credenciais.txt`, acesso somente root.
Nenhuma conta, personagem, senha ou log da VM original e distribuido.
Os SQL incluem os schemas completos e apenas tabelas de configuracao/catalogo.
O arquivo `cliente-connect.ini` informa IP e porta para configurar o cliente v15
ja compativel; este repositorio nao inclui o cliente nem modelos/texturas.

```bash
cd /root/hxsy
./status
./start --daemon       # inicia em segundo plano
./stop                 # encerra somente processos desta instalacao
./account_creator.sh   # cria outra conta local
./account_creator.sh gm NomeDoPersonagem 8
```

Depois de conceder GM, saia e entre novamente. A conta inicial nao recebe um
personagem automatico. Logs por servico: `Logs/Startup`. O servico systemd tem
nome exclusivo registrado em `installer/service-name`; nao e habilitado no boot.
Para checar opcoes sem instalar: `bash instalador.sh --help` ou
`bash instalador.sh --dry-run --ip=192.168.1.100`.

## Limites conhecidos

Este e o estado do v15 com conteudo incorporado, nao um servidor nativo v18.
Catch Spirit e a UI de seis slots da classe22 nao estavam instalados na origem.
Nebula Tears e certos campos modernos de Eidolons continuam pendentes.
Animacoes, Z e ataque basico corrigidos no cliente exigem aquele cliente ajustado.
O instalador nao transforma funcionalidades incompletas em implementadas.

Na primeira partida, aguarde ate 2 minutos para terminar de carregar os catalogos antes de fazer login.

Os resultados verificados desta release ficam em TESTES.json.
Os dois arquivos de instalacao estao na secao [Releases](https://github.com/joelysom/HXSY/releases/latest).
O ZIP e disponibilizado como anexo de release por causa do tamanho.
