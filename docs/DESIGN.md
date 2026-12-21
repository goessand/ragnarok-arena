# Ragnarök Arena: resumo do design

Documento completo (Claude Doc): https://claude.ai/artifact/PRHaXw7wXKwquRqd7ETppF

- **Partida:** 3v3, rodadas de 2 a 3 minutos, vence quem ganhar 5 primeiro. Sem respawn na rodada.
  Uma nevasca fecha o mapa a partir dos 60 s. Quem perde a rodada ganha mais pontos de kit.
- **Combate:** terceira pessoa por cima do ombro. Machado de arremesso (busca depois de jogar), arco com
  queda de flecha, lança, escudo frontal com estamina, esquiva com recarga. Golpe nas costas dá 1,5x.
- **Kits:** 30 pontos por time a cada rodada para arco, lança, escudo, cota de malha, corno de guerra,
  hidromel e runa de armadilha.
- **Mapas:** Fiorde, Aldeia em chamas, Ponte de gelo, Templo de Odin. Pequenos, verticais, 3 rotas.
- **Progressão:** baús ganhos jogando dão fragmentos que liberam e evoluem itens (níveis 1 a 5).
- **Monetização:** itens pagos um pouco mais fortes, sempre com uma fraqueza, teto de 15% de vantagem,
  também obtíveis jogando, e com bônus pela metade na ranqueada. Mais cosméticos e passe de temporada.
- **Fila global:** lobby, fila no MemoryStore para todos os servidores, matchmaker por rank que abre a
  faixa com o tempo, servidor reservado com TeleportService. Bots completam depois de 45 s.
- **Bots:** mesmas regras dos jogadores, estados (patrulha, combate, defesa, flanco, recuo, buscar machado),
  três dificuldades pelo rank, tag [BOT], fora da ranqueada.
