import SwiftUI

/// Italian help content.
extension GuideTopic {
    var italianSection: GuideSection {
        switch self {
        case .start:
            GuideSection(
                title: "Benvenuto", symbol: "hand.wave.fill", color: Color(hex: 0x3B82F6),
                intro: "AgentDeck raccoglie in un posto solo la configurazione di tutti gli assistenti AI installati sul Mac (Claude Code, Cursor, Codex, Claude Desktop): skill, server MCP, rules, file di istruzioni, agenti, comandi e memoria. Puoi vederla, creare e installare nuovi elementi, copiarli tra progetti e tool, ripulire e ripristinare.",
                blocks: [
                    .heading("Primi passi"),
                    .steps([
                        "Apri **Progetti** e premi **Aggiungi progetto** (o trascina una cartella sulla finestra o sulla sidebar). Puoi aggiungere anche i progetti suggeriti da Claude Code.",
                        "Apri un progetto: vedi cosa usa ogni tool, sia ciò che sta nel progetto sia ciò che eredita dalla configurazione globale.",
                        "Se a un tool manca qualcosa, clicca **+** nella sua colonna per copiarglielo, oppure usa **Importa…** per portare elementi da altri progetti.",
                        "Usa **Nuovo…** per creare una skill, un server MCP, una rule, un agente o un comando, oppure il **Marketplace** per installarne di pronti.",
                        "Clicca l'**occhio** accanto a un elemento per leggerlo, modificarlo o aprirlo nel tuo editor.",
                    ]),
                    .tip("Prima di ogni modifica AgentDeck salva un backup: qualsiasi cosa fai si può annullare da **Impostazioni › Backup**."),
                    .heading("Dove trovare questa guida"),
                    .bullets([
                        "**Aiuto › Guida di AgentDeck** nella barra dei menu, oppure **⌘?** da qualsiasi punto dell'app.",
                        "Il bottone **?** in alto a destra in ogni pagina apre l'argomento di quella pagina.",
                        "Il bottone **?** nel pannello della barra dei menu.",
                    ]),
                    .paragraph("Nuovo a skill, rules o agenti? Parti da **Tipi di elemento**: spiega a cosa serve ognuno."),
                ]
            )
        case .concepts:
            GuideSection(
                title: "Concetti", symbol: "lightbulb.fill", color: Color(hex: 0xF59E0B),
                intro: "Pochi concetti spiegano tutto quello che vedi nell'app.",
                blocks: [
                    .heading("Ambito: globale o progetto"),
                    .paragraph("Ogni elemento vive **globalmente** (nella tua cartella utente, valido ovunque, es. `~/.claude/skills`) oppure in un **progetto** (nella cartella del progetto, es. `.claude/skills`). In un progetto un tool usa entrambi: quelli del progetto più quelli globali."),
                    .heading("Tipi di elemento"),
                    .table([
                        ("Skill", "Cartelle con un SKILL.md: istruzioni e risorse che l'agente carica quando servono."),
                        ("Server MCP", "Strumenti esterni (browser, database, API) collegati all'agente."),
                        ("Rules", "Regole per l'agente, anche limitate a certi file (globs/paths)."),
                        ("Istruzioni", "File sempre caricati: CLAUDE.md, AGENTS.md."),
                        ("Agenti", "Sotto-agenti specializzati definiti in markdown."),
                        ("Comandi", "Comandi personalizzati (slash command)."),
                        ("Memoria", "Ciò che Claude Code impara e ricorda su un progetto."),
                    ]),
                    .heading("Chi vede cosa"),
                    .paragraph("Ogni tool legge da un elenco di percorsi. Un percorso può essere letto da più tool: per esempio `AGENTS.md` è letto da Cursor e Codex, e Cursor legge anche `~/.claude/skills`. Le spunte colorate nelle tabelle indicano quali tool vedono un elemento."),
                    .table([
                        ("✓ pieno", "Il tool lo vede dal suo percorso nativo."),
                        ("✓ con «compat.»", "Il tool lo vede leggendo il percorso di un altro tool."),
                        ("+", "Il tool non lo vede: clicca per copiarglielo."),
                        ("–", "Il tool non supporta quel tipo di elemento in questo ambito."),
                    ]),
                    .heading("Tre posti diversi"),
                    .table([
                        ("**Globale** (sidebar)", "Vedi e modifichi skill, MCP, rules… nella configurazione utente (`~/.cursor`, `~/.claude`, …)."),
                        ("**Tool**", "Stato di installazione, conteggi e **percorsi globali** per ogni assistente; apri **Percorsi · Globale** per vedere cosa esiste su disco."),
                        ("**Percorsi di scansione**", "Elenco tecnico di **dove AgentDeck cerca** (nativo, compatibilità, percorsi personalizzati). Non sostituisce Globale: non crea file, dice solo all'app dove guardare."),
                    ]),
                ]
            )
        case .kinds:
            GuideSection(
                title: "Tipi di elemento", symbol: "square.stack.3d.up.fill", color: Color(hex: 0x6366F1),
                intro: "A cosa serve ogni tipo di elemento, quando l'assistente lo usa e dove lo legge ogni tool.",
                blocks: [
                    .heading("Skill"),
                    .paragraph("Una **skill** è una cartella con uno `SKILL.md` (più eventuali script, modelli, riferimenti). La sua descrizione dice all'assistente **quando** è utile; le istruzioni complete vengono caricate **solo quando servono**, quindi puoi averne tante senza riempire il contesto. Usale per procedure e know-how: «come scriviamo le release notes», «come si costruisce una schermata con la nostra libreria UI»."),
                    .table([
                        ("Claude Code", "~/.claude/skills · .claude/skills"),
                        ("Cursor", "~/.cursor/skills · .cursor/skills · .agents/skills (e quelle di Claude e Codex, vedi Domande frequenti)"),
                        ("Codex", "~/.agents/skills · .agents/skills (prima: ~/.codex/skills)"),
                        ("Condivisa", "`.agents/skills`: la cartella del CLI skills, letta da Cursor e Codex. Vedi **Skills CLI**."),
                    ]),
                    .heading("Server MCP"),
                    .paragraph("Un **server MCP** dà all'assistente nuovi **strumenti**: un browser, un database, un'API, la documentazione della tua azienda. È un programma **locale** che il tool avvia (comando + argomenti) oppure un servizio **remoto** (URL). L'assistente usa i suoi strumenti quando il compito li richiede."),
                    .table([
                        ("Claude Code", "~/.claude.json · .mcp.json (condiviso) o ~/.claude.json per progetto (locale)"),
                        ("Cursor", "~/.cursor/mcp.json · .cursor/mcp.json"),
                        ("Codex", "~/.codex/config.toml · .codex/config.toml"),
                        ("Claude Desktop", "claude_desktop_config.json (solo globale, server locali)"),
                    ]),
                    .heading("Rules"),
                    .paragraph("Le **rules** sono linee guida brevi che l'assistente deve seguire: stile, convenzioni, cose da evitare. Possono essere **sempre attive** o valere **solo per alcuni file** (es. `src/**/*.ts`). A differenza delle skill vengono applicate in automatico, non scelte."),
                    .table([
                        ("Claude Code", ".claude/rules/*.md (paths: le limita ad alcuni file)"),
                        ("Cursor", ".cursor/rules/*.mdc (globs, alwaysApply)"),
                    ]),
                    .heading("Istruzioni"),
                    .paragraph("I **file di istruzioni** vengono caricati all'inizio di **ogni** sessione: contesto del progetto, comandi da usare, architettura. Tienili brevi ed essenziali."),
                    .table([
                        ("CLAUDE.md", "Claude Code (globale ~/.claude/CLAUDE.md, progetto CLAUDE.md)"),
                        ("AGENTS.md", "Cursor e Codex (progetto), Codex anche ~/.codex/AGENTS.md"),
                    ]),
                    .heading("Agenti"),
                    .paragraph("Gli **agenti** (sub-agenti) sono assistenti specializzati a cui l'assistente principale può **delegare** un compito: un revisore di codice, uno che sistema i test, un esperto del tuo framework. Ognuno è un file markdown con nome, descrizione (quando usarlo) e istruzioni proprie; può essere limitato ad alcuni strumenti e usare un altro modello. Lavora in un **contesto separato** e restituisce solo il risultato, lasciando pulita la conversazione principale. Vedi **Agenti: un esempio**."),
                    .table([
                        ("Claude Code", "~/.claude/agents · .claude/agents"),
                        ("Cursor", "~/.cursor/agents · .cursor/agents"),
                    ]),
                    .heading("Comandi"),
                    .paragraph("I **comandi** sono prompt salvati che lanci **tu** scrivendo `/nome` nella chat (es. `/release-notes`). L'assistente non li sceglie da solo: sono scorciatoie per richieste che ripeti."),
                    .table([
                        ("Claude Code", "~/.claude/commands · .claude/commands"),
                        ("Cursor", "~/.cursor/commands · .cursor/commands"),
                    ]),
                    .heading("Memoria"),
                    .paragraph("La **memoria** è ciò che Claude Code annota da solo mentre lavora (preferenze, decisioni, fatti sul progetto) e rilegge nelle sessioni successive. Puoi rivederla e correggerla in **Memoria**."),
                    .heading("Quale usare?"),
                    .table([
                        ("Sempre valido, breve", "Istruzioni (CLAUDE.md / AGENTS.md)"),
                        ("Una regola per alcuni file", "Rule"),
                        ("Una procedura usata ogni tanto", "Skill"),
                        ("Un compito da delegare", "Agente"),
                        ("Una richiesta che ripeti", "Comando"),
                        ("Accesso a un sistema esterno", "Server MCP"),
                    ]),
                ]
            )
        case .agentsExample:
            GuideSection(
                title: "Agenti: un esempio", symbol: "person.crop.square.fill", color: Color(hex: 0x4B6584),
                intro: "Un agente è un collega a cui il tuo assistente può passare un compito. Un esempio concreto mostra come funziona e perché è utile.",
                blocks: [
                    .heading("Il problema"),
                    .paragraph("Chiedi a Claude Code di aggiungere una funzione. Quando ha finito vuoi una revisione attenta: bug, sicurezza, le vostre convenzioni. Se lo stesso assistente rivede il proprio lavoro nella stessa conversazione, è condizionato da ciò che ha appena scritto, e la conversazione si riempie del lavoro di revisione."),
                    .heading("L'agente"),
                    .paragraph("Crei una volta sola un agente `code-reviewer`. È un file markdown come questo:"),
                    .code("""
                    ---
                    name: code-reviewer
                    description: Rivede le modifiche al codice cercando bug, problemi di sicurezza e scostamenti dalle convenzioni. Usalo quando hai finito una modifica, prima del commit.
                    tools: Read, Grep, Glob, Bash
                    model: sonnet
                    ---
                    Sei un revisore esperto. Guarda le modifiche attuali (git diff) e segnala:
                    1. Bug e casi limite, con file e riga
                    2. Problemi di sicurezza
                    3. Scostamenti dalle convenzioni del progetto
                    Non modificare i file: solo segnalazioni, dalla più grave.
                    """),
                    .table([
                        ("name", "come lo chiamate tu e l'assistente"),
                        ("description", "QUANDO usarlo: è ciò che fa scegliere l'agente all'assistente"),
                        ("tools", "cosa può fare (qui: leggere ed eseguire comandi, non modificare)"),
                        ("model", "facoltativo: un modello più veloce o economico del principale"),
                        ("contenuto", "le sue istruzioni, come un briefing per un collega"),
                    ]),
                    .heading("Cosa succede quando lo usi"),
                    .steps([
                        "Chiedi: «aggiungi la paginazione all'elenco ordini». Claude Code scrive il codice come al solito.",
                        "Quando ha finito, legge la descrizione dell'agente («usalo quando hai finito una modifica») e passa la revisione a `code-reviewer`. Puoi anche chiederlo esplicitamente: «fai controllare le modifiche a code-reviewer».",
                        "L'agente parte con un **contesto pulito**: solo le sue istruzioni e i suoi strumenti. Legge il diff e i file che gli servono.",
                        "Restituisce un rapporto breve. L'assistente principale corregge i problemi e ti dice cosa ha cambiato.",
                    ]),
                    .heading("Perché è utile"),
                    .bullets([
                        "**Occhi nuovi**: non vede la conversazione principale, quindi non ne è condizionato.",
                        "**Conversazione pulita**: il lungo lavoro di revisione resta dentro l'agente; a te arriva solo il risultato.",
                        "**Sicuro**: con strumenti di sola lettura non può modificare i tuoi file.",
                        "**Sempre uguale**: la checklist si scrive una volta e si riusa in ogni progetto in cui lo installi.",
                        "**Più economico**: può usare un modello più leggero del principale.",
                    ]),
                    .heading("Altre idee"),
                    .table([
                        ("test-fixer", "esegue i test, capisce perché falliscono e li sistema"),
                        ("framework-expert", "risponde a domande sul tuo framework (es. Nitrogen) usando le sue skill e il server MCP della documentazione"),
                        ("migration-writer", "scrive le migrazioni del database secondo le vostre convenzioni"),
                        ("docs-writer", "aggiorna README e documentazione dopo una modifica"),
                    ]),
                    .heading("Crearlo in AgentDeck"),
                    .steps([
                        "Apri **Agenti** e premi **Nuovo…**.",
                        "Nome `code-reviewer`, una descrizione che dica **quando** usarlo, e le istruzioni come contenuto.",
                        "Scegli **dove** (Globale per averlo in ogni progetto, o un singolo progetto) e **per quali tool** (Claude Code, Cursor).",
                        "Premi **Installa**. Per limitare gli strumenti o scegliere un modello, aprilo con l'occhio › **Modifica** e aggiungi le righe `tools:` e `model:` all'intestazione.",
                        "In Claude Code il comando `/agents` elenca gli agenti che vede.",
                    ]),
                    .heading("Eseguirlo da AgentDeck"),
                    .paragraph("Un agente è solo un insieme di istruzioni: non è legato a un tool né a una cartella. Quando lo esegui scegli **con quale tool** e **in quale cartella**, e AgentDeck gli passa l'agente, quindi funziona anche dove non è installato."),
                    .steps([
                        "Premi **Esegui…** nella pagina dell'agente, o il bottone verde **play** accanto all'agente in un progetto o nella libreria Agenti.",
                        "**Con**: scegli il tool (uno qualsiasi con la riga di comando installata: Claude Code, Cursor, Codex).",
                        "**In**: scegli un progetto, la cartella Inizio o **Altra cartella…** per una cartella qualsiasi.",
                        "Se vuoi scrivi il **compito** (es. «formatta i file modificati oggi»), poi premi **Esegui**.",
                        "Si apre il Terminale con la sessione già avviata: segui l'agente e puoi continuare a parlarci. **Comando** mostra (e copia) il comando esatto.",
                    ]),
                    .table([
                        ("Claude Code", "la sessione gira come l'agente (`--agents` + `--agent`), con i suoi strumenti e il suo modello"),
                        ("Cursor, Codex", "nessuna opzione per gli agenti: la sessione parte con le istruzioni dell'agente e il tuo compito; i limiti di strumenti e modello non si applicano"),
                    ]),
                    .tip("Scrivi la descrizione come «usalo quando… / dopo…»: con una descrizione vaga («un revisore di codice») l'assistente sceglie l'agente da solo di rado."),
                ]
            )
        case .overview:
            GuideSection(
                title: "Panoramica", symbol: "sparkles.rectangle.stack", color: Color(hex: 0x3B82F6),
                intro: "Il riepilogo di tutto: quanti tool hai, quante skill, MCP e rules, quanti progetti.",
                blocks: [
                    .bullets([
                        "Clicca una **tile** per andare alla sezione corrispondente.",
                        "La sezione **Tool** mostra se ogni assistente è installato e quanti elementi globali ha.",
                        "La sezione **Progetti** apre direttamente un progetto.",
                    ]),
                ]
            )
        case .projects:
            GuideSection(
                title: "Progetti", symbol: "folder.fill", color: Color(hex: 0xF59E0B),
                intro: "Le cartelle dei tuoi progetti. Per ognuna AgentDeck legge la configurazione di ogni tool.",
                blocks: [
                    .heading("Aggiungere un progetto"),
                    .steps([
                        "Premi **Aggiungi progetto** (⌘O, o in fondo alla sidebar) e scegli una o più cartelle,",
                        "oppure trascina le cartelle dal Finder sulla finestra o sulla sidebar,",
                        "oppure premi **Aggiungi** accanto a un progetto **suggerito da Claude Code**.",
                    ]),
                    .heading("Gestire i progetti"),
                    .bullets([
                        "Clic destro su una card: **Mostra nel Finder**, **Rinomina…**, **Rimuovi dalla lista** (la cartella non viene toccata).",
                        "Filtri: **Configurati** mostra i progetti con configurazione propria, **Solo globali** quelli che usano solo la configurazione globale.",
                        "Le chip sulla card riassumono cosa c'è nel progetto (es. «4 rules», «AGENTS.md»); le icone mostrano quali tool hanno qualcosa lì.",
                    ]),
                ]
            )
        case .projectPage:
            GuideSection(
                title: "Pagina del progetto", symbol: "folder.badge.gearshape", color: Color(hex: 0xF59E0B),
                intro: "La configurazione effettiva del progetto: cosa vede ogni tool lavorando qui.",
                blocks: [
                    .heading("Come leggerla"),
                    .bullets([
                        "Le **tile dei tool** in alto dicono quanti elementi del tipo scelto vede ogni tool e quale file di istruzioni usa. Clicca una tile per evidenziare solo ciò che vede quel tool.",
                        "Scegli il **tipo** (Skill, MCP, Rules…) con il selettore.",
                        "**In questo progetto**: ciò che sta nella cartella del progetto.",
                        "**Ereditate dal globale**: la configurazione globale che vale anche qui.",
                        "Se un elemento del progetto ha lo stesso nome di uno globale, compare «sostituisce la globale»: in quel progetto vale la versione di progetto.",
                    ]),
                    .heading("Azioni"),
                    .bullets([
                        "**+** nella colonna di un tool: rende l'elemento disponibile a quel tool (copia con conversione).",
                        "**Importa…**: porta nel progetto elementi da altri progetti o dal globale.",
                        "Clic su un elemento: apre il dettaglio.",
                        "In alto: **Percorsi** (dove cerca ogni tool in questo progetto), **Memoria** (se Claude Code ne ha una per il progetto), menu **…** (Finder, Rinomina, Rimuovi).",
                    ]),
                ]
            )
        case .global:
            GuideSection(
                title: "Globale", symbol: "globe", color: Color(hex: 0x14B8A6),
                intro: "La configurazione dell'utente, valida in tutti i progetti. Funziona come la pagina di un progetto: tile dei tool, selettore del tipo, Nuovo…, Importa… e + per rendere un elemento disponibile a un altro tool.",
                blocks: [
                    .paragraph("Qui trovi per esempio `~/.claude/skills`, `~/.cursor/mcp.json`, `~/.codex/config.toml` e il file di Claude Desktop."),
                    .tip("Le skill integrate nei tool (es. quelle di Cursor in `~/.cursor/skills-cursor`) sono nascoste: mostrale con la casella «Mostra le skill integrate nei tool». Non si possono modificare né eliminare."),
                ]
            )
        case .library:
            GuideSection(
                title: "Skill, MCP, Rules…", symbol: "square.grid.2x2.fill", color: Color(hex: 0x8B5CF6),
                intro: "Una libreria per ogni tipo: tutti gli elementi con lo stesso nome raggruppati, ovunque si trovino. Per sapere a cosa serve ogni tipo vedi **Tipi di elemento**.",
                blocks: [
                    .bullets([
                        "Ogni card dice **dove** si trova l'elemento (Globale, nomi dei progetti) e quali tool lo vedono.",
                        "«**copie identiche**» o «**N versioni diverse**»: utile per capire se un progetto ha una versione vecchia.",
                        "Filtro **In più posti**: solo gli elementi presenti in più posizioni.",
                        "L'**occhio** apre l'anteprima; un clic sulla card apre il dettaglio.",
                        "**Nuovo…** crea un elemento di questo tipo (vedi Creare e installare).",
                    ]),
                    .tip("Per allineare una skill tra progetti: aprila, guarda **Presente anche in**, poi usa **Copia in…** verso i progetti che hanno la versione vecchia."),
                ]
            )
        case .item:
            GuideSection(
                title: "Dettaglio elemento", symbol: "doc.text.magnifyingglass", color: Color(hex: 0x6366F1),
                intro: "Tutto su un singolo elemento.",
                blocks: [
                    .bullets([
                        "**Chi lo vede**: per ogni tool, se lo vede e come. **Rendi disponibile** lo copia al tool che non lo vede.",
                        "**Posizione**: file o cartella, con Mostra nel Finder e Apri (con l'editor predefinito).",
                        "**Presente anche in**: lo stesso elemento in altri progetti, con «identica» o «diversa».",
                        "**Contenuto**: il markdown formattato (passa a Sorgente per il testo grezzo), o la configurazione del server MCP con i token nascosti. **Modifica** cambia il file, con backup.",
                        "**Copia in…**: verso altri progetti o tool. **Elimina…**: con conferma e backup. Per gli agenti, **Esegui…** li avvia nel Terminale.",
                    ]),
                    .tip("L'occhio, accanto agli elementi nelle pagine dei progetti, nelle librerie e nei fogli Copia, Importa e Ripristino, apre un'anteprima rapida con Modifica, Apri nell'editor e Mostra nel Finder. L'editor si sceglie in Impostazioni › Generale."),
                ]
            )
        case .copy:
            GuideSection(
                title: "Copiare tra progetti e tool", symbol: "doc.on.doc.fill", color: Color(hex: 0x3B82F6),
                intro: "Copia in… porta un elemento verso uno o più progetti (o il globale) per un tool, convertendolo nel formato giusto.",
                blocks: [
                    .steps([
                        "Apri l'elemento e premi **Copia in…** (o clic destro › Copia in…).",
                        "Scegli le **destinazioni** (anche più progetti insieme) e il **tool**.",
                        "Controlla l'**anteprima**: per ogni destinazione vedi il percorso e lo stato (Nuovo, Già uguale, Esiste diverso, Non possibile) con le conversioni applicate.",
                        "Se esiste già, scegli **Sovrascrivi**, **Aggiungi in fondo** (solo istruzioni) o **Salta**, poi premi **Copia**.",
                    ]),
                    .heading("Conversioni automatiche"),
                    .table([
                        ("MCP → Claude Code", "aggiunge \"type\": \"http\" ai server remoti; ${env:X} → ${X}"),
                        ("MCP → Cursor", "${X} → ${env:X}"),
                        ("MCP → Codex", "scrive [mcp_servers.nome] nel TOML; headers → http_headers"),
                        ("MCP → Claude Desktop", "solo server locali: i remoti si aggiungono come connettori"),
                        ("Rule Cursor → Claude", ".mdc → .claude/rules/*.md, globs → paths"),
                        ("Rule Claude → Cursor", "paths → globs + alwaysApply"),
                        ("CLAUDE.md ↔ AGENTS.md", "copia o aggiunta in fondo"),
                    ]),
                    .warning("Se un server MCP contiene token in chiaro, l'anteprima lo segnala: verranno copiati così come sono. Nei file di progetto meglio usare variabili ${…}."),
                ]
            )
        case .importing:
            GuideSection(
                title: "Importare in un progetto", symbol: "square.and.arrow.down.fill", color: Color(hex: 0x22C55E),
                intro: "Il contrario di Copia in…: dalla pagina di un progetto scegli cosa portarci.",
                blocks: [
                    .steps([
                        "Nella pagina del progetto premi **Importa…**.",
                        "Scegli il tipo e spunta gli elementi, raggruppati per provenienza (Globale e altri progetti).",
                        "Scegli il tool di destinazione, controlla l'anteprima e premi **Importa**.",
                    ]),
                ]
            )
        case .creating:
            GuideSection(
                title: "Creare e installare", symbol: "plus.square.fill", color: Color(hex: 0x22C55E),
                intro: "Crea nuove skill, server MCP, rules, agenti e comandi, e installali per più tool e progetti insieme.",
                blocks: [
                    .steps([
                        "Premi **Nuovo…** in una libreria (es. Skill) o nella pagina di un progetto.",
                        "Compila i campi. Le skill si possono **scrivere** nell'app, prendere **da una cartella** con uno SKILL.md, o scaricare **da GitHub** (link alla cartella della skill).",
                        "Scegli **dove** (Globale e/o progetti) e **per quali tool**.",
                        "Controlla l'**anteprima**: ogni tool riceve il suo formato e la sua posizione. Premi **Installa**.",
                    ]),
                    .table([
                        ("Server MCP", "locale (comando, argomenti, variabili) o remoto (URL, intestazioni)"),
                        ("Rule", "sempre attiva, o solo per alcuni file (pattern come src/**/*.ts)"),
                        ("Skill", "nome, descrizione e istruzioni in markdown (SKILL.md)"),
                        ("Agente / Comando", "nome, descrizione e contenuto markdown"),
                    ]),
                    .tip("Scrivi i token come `${NOME}` invece del valore: vengono convertiti nella sintassi di ogni tool e non finiscono nei file di progetto."),
                ]
            )
        case .marketplace:
            GuideSection(
                title: "Marketplace", symbol: "shippingbox.fill", color: Color(hex: 0xF97316),
                intro: "Skill da repository GitHub e server MCP dal Marketplace Claude (connettori) e dal registry MCP ufficiale, installabili in un passo.",
                blocks: [
                    .steps([
                        "Apri **Marketplace** e scegli **Skill** o **Server MCP**.",
                        "Cerca, poi usa l'occhio per l'**anteprima** (lo SKILL.md di una skill) o la freccia per aprire la pagina di origine.",
                        "Premi **Installa…**: si apre il foglio Nuovo già compilato. Scegli dove e per quali tool, poi **Installa**.",
                    ]),
                    .bullets([
                        "Le fonti delle skill sono repository GitHub (`anthropics/skills` di default). Aggiungine altre in **Impostazioni › Generale**, es. `proprietario/repo` o il link a una cartella.",
                        "**Server MCP** mostra i connettori ufficiali di Claude (es. Spark, Gmail, Notion) e i risultati da registry.modelcontextprotocol.io. Le estensioni desktop come **Spark** scaricano un `.mcpb` in Application Support; Spark Mail deve essere aperto con **Spark CLI** attivo (Impostazioni › AI Agents).",
                        "«Installata» vuol dire che un elemento con quel nome esiste già da qualche parte.",
                        "Il marketplace usa la rete solo quando è aperto. Si spegne da Impostazioni › Generale. (A parte questo, AgentDeck controlla solo i propri aggiornamenti.)",
                    ]),
                    .heading("Limiti di GitHub"),
                    .paragraph("Senza token GitHub permette circa 60 elenchi all'ora; il contenuto dei file non ha limiti e gli elenchi sono salvati in cache, quindi l'uso normale resta molto sotto. Se il limite si raggiunge, il marketplace dice fino a quando e continua a mostrare i dati salvati. Per alzare il limite accedi con la CLI di GitHub (`gh auth login`, usata in automatico) o incolla un token in Impostazioni › Generale (resta nel Portachiavi)."),
                    .warning("Elementi di terzi: le skill possono contenere script e i server MCP eseguono codice sul tuo Mac. Controlla il contenuto prima di installare."),
                ]
            )
        case .skillsCLI:
            GuideSection(
                title: "Skills CLI", symbol: "shippingbox.circle.fill", color: Color(hex: 0x10B981),
                intro: "Il programma da riga di comando `skills` (skills.sh, `npx skills add …`) installa le skill in una cartella condivisa da più assistenti: `.agents/skills` nel progetto, `~/.agents/skills` a livello globale. Questa sezione compare se il CLI è stato usato su questo Mac o se esiste una cartella condivisa.",
                blocks: [
                    .heading("Chi legge la cartella condivisa"),
                    .table([
                        ("Cursor", "Sempre: `.agents/skills` è una delle sue cartelle. (La riga di comando di Cursor non carica ancora `~/.agents/skills`, è un bug noto.)"),
                        ("Codex", "Sempre: è la cartella in cui Codex cerca le skill."),
                        ("Claude Code", "Solo dove attivi **Claude Code la legge**."),
                    ]),
                    .heading("Far leggere la cartella a Claude Code"),
                    .steps([
                        "Apri **Skills CLI**. Ogni cartella condivisa (globale e per progetto) ha la sua sezione.",
                        "Attiva **Claude Code la legge**: AgentDeck crea un collegamento per ogni skill in `.claude/skills` (come fa il CLI quando scegli Claude Code).",
                        "A ogni aggiornamento AgentDeck collega le skill nuove e toglie i collegamenti di quelle sparite.",
                        "Disattivalo per togliere i collegamenti: vengono rimossi solo quelli che puntano a `.agents/skills` (con backup); le skill restano dove sono.",
                    ]),
                    .bullets([
                        "I collegamenti sono relativi (`../../.agents/skills/nome`): funzionano anche se sposti il progetto o li metti nel repository.",
                        "Se in `.claude/skills` c'è già una skill vera con lo stesso nome, AgentDeck non la tocca e la segnala come «nome già usato».",
                        "Cursor legge anche `.claude/skills` per compatibilità: con i collegamenti attivi potrebbe vedere due volte la stessa skill.",
                    ]),
                    .heading("Le skill e la loro origine"),
                    .bullets([
                        "Etichetta **owner/repo**: installata dal CLI (registrata nel suo file di lock, `~/.agents/.skill-lock.json` o `skills-lock.json` del progetto). Passaci sopra per vedere origine, commit e data.",
                        "**aggiunta a mano**: è nella cartella ma non nel file di lock; il CLI non può aggiornarla.",
                        "L'occhio mostra e modifica SKILL.md; il menu `…` apre i dettagli, mostra la cartella nel Finder o rimuove la skill con il CLI.",
                    ]),
                    .heading("Usare il CLI"),
                    .paragraph("**Installa skill…**, **Controlla aggiornamenti**, **Aggiorna tutte** e **Rimuovi con il CLI…** aprono il Terminale con il comando `skills` (tramite `npx` se non è installato globalmente), così puoi rispondere alle sue domande. Quando ha finito, aggiorna AgentDeck (⌘R). AgentDeck non usa la rete per questo."),
                    .warning("Le skill di terzi possono contenere script: controlla cosa installi."),
                ]
            )
        case .memory:
            GuideSection(
                title: "Memoria", symbol: "brain.head.profile", color: Color(hex: 0xEC4899),
                intro: "Ciò che Claude Code ricorda tra una sessione e l'altra, per ogni progetto (`~/.claude/projects/<progetto>/memory`).",
                blocks: [
                    .bullets([
                        "Ogni card è un progetto con il numero di ricordi per tipo (user, feedback, project, reference).",
                        "Apri un progetto: **MEMORY.md** è l'indice caricato a ogni sessione; sotto ci sono i singoli ricordi.",
                        "Clicca un ricordo per **leggerlo e modificarlo** (Salva), oppure **Elimina** (anche la sua riga nell'indice viene tolta).",
                        "**Svuota memoria…** cancella tutti i ricordi del progetto (con backup).",
                    ]),
                    .paragraph("Le istruzioni fisse (CLAUDE.md) non sono memoria: si trovano in **Istruzioni**."),
                    .tip("Cursor e Codex non salvano la memoria in file gestibili (Cursor la tiene nel suo database o nel cloud), quindi qui c'è solo Claude Code."),
                ]
            )
        case .tools:
            GuideSection(
                title: "Tool", symbol: "wrench.and.screwdriver.fill", color: Color(hex: 0x64748B),
                intro: "Gli assistenti installati e i percorsi globali che leggono.",
                blocks: [
                    .bullets([
                        "Ogni card mostra se il tool è installato e quante skill, MCP, rules e istruzioni globali vede.",
                        "Sotto, per ogni tool, i **percorsi globali** (pallino verde = esiste) e cosa cerca in ogni progetto.",
                        "Il menu **…** della card: **Mostra percorsi** (vista per ambito) e **Ripristino di fabbrica…**.",
                        "In **Percorsi · Globale** trovi anche il pulsante verso **Percorsi di scansione** (compatibilità e regole personalizzate).",
                    ]),
                    .tip("Per **aggiungere o cambiare** skill/MCP globali usa la pagina **Globale**, non Percorsi di scansione."),
                ]
            )
        case .reset:
            GuideSection(
                title: "Ripristino di fabbrica", symbol: "arrow.counterclockwise", color: Color(hex: 0xEF4F5A),
                intro: "Riporta un tool allo stato iniziale togliendo ciò che hai aggiunto: skill, MCP, rules, agenti, comandi, istruzioni e (per Claude Code) la memoria.",
                blocks: [
                    .steps([
                        "In **Tool** apri il menu **…** del tool e scegli **Ripristino di fabbrica…**.",
                        "Scegli **dove** (Globale e/o progetti) e **cosa**: niente è preselezionato.",
                        "Controlla l'elenco **Verrà rimosso**. «Sparisce anche per…» indica elementi condivisi con altri tool.",
                        "Scrivi il **nome del tool** per confermare e premi **Rimuovi**.",
                    ]),
                    .bullets([
                        "Si rimuove solo ciò che appartiene al tool. Gli elementi di altri tool letti in compatibilità restano (es. le skill di Claude viste da Cursor).",
                        "Dai file condivisi come `~/.claude.json` si toglie solo la voce del server: il resto del file resta intatto.",
                        "Le skill integrate nei tool non si toccano.",
                    ]),
                    .tip("Tutto finisce in un unico backup: **Impostazioni › Backup › Ripristina** rimette ogni cosa com'era."),
                ]
            )
        case .reads:
            GuideSection(
                title: "Percorsi di scansione", symbol: "folder.badge.gearshape", color: Color(hex: 0x06B6D4),
                intro: "Quali cartelle AgentDeck controlla per ogni tool. Per modificare skill e MCP globali usa **Globale** e **Tool**; qui regoli la discovery (compatibilità e percorsi personalizzati).",
                blocks: [
                    .table([
                        ("nativo", "Percorso che il tool legge per conto suo."),
                        ("compatibilità", "Percorso di un altro tool che questo tool può leggere (es. Cursor → .claude/skills)."),
                        ("personalizzato", "Aggiunto da te."),
                    ]),
                    .bullets([
                        "Usa l'interruttore per attivare o disattivare un percorso: AgentDeck riscansiona subito.",
                        "**Aggiungi percorso**: tool, ambito, tipo (skill, MCP, …) e percorso relativo o assoluto.",
                    ]),
                    .heading("Ambito di un percorso"),
                    .table([
                        ("**Globale**", "Un solo posto nella home utente, es. `~/.claude/rules`. Usa `~/` o un path assoluto."),
                        ("**Ogni progetto**", "Lo stesso path **relativo** in **tutti** i progetti della lista AgentDeck, es. `.claude/skills`."),
                        ("**Progetti selezionati**", "Come «ogni progetto», ma solo nelle cartelle che spunti nella lista (utile se hai molti repo e il path vale solo in alcuni)."),
                    ]),
                    .paragraph("Avere un'app installata (es. Spark Mail) **non** aggiunge qui nulla: serve un percorso o un marketplace; Percorsi di scansione descrive solo dove **AgentDeck** guarda su disco."),
                    .heading("Percorsi nella pagina progetto"),
                    .paragraph("Il link **Percorsi** dentro un progetto mostra cosa AgentDeck controlla **in quel progetto** (non la lista completa né le regole personalizzate). Per la mappa completa e le compatibilità usa questa sezione **Percorsi di scansione**."),
                    .heading("Percorsi predefiniti"),
                    .table([
                        ("Claude Code · globale", "~/.claude.json (MCP), ~/.claude/skills, agents, commands, rules, CLAUDE.md"),
                        ("Claude Code · progetto", ".mcp.json, .claude/skills, agents, commands, rules, CLAUDE.md, CLAUDE.local.md"),
                        ("Cursor · globale", "~/.cursor/mcp.json, ~/.cursor/skills, ~/.agents/skills, agents, commands (+ ~/.claude/skills, ~/.codex/skills, compatibilità)"),
                        ("Cursor · progetto", ".cursor/mcp.json, .cursor/rules, skills, agents, commands, .agents/skills, AGENTS.md (+ .claude/skills, .codex/skills)"),
                        ("Codex · globale", "~/.codex/config.toml (MCP), ~/.agents/skills, ~/.codex/skills (legacy), ~/.codex/AGENTS.md"),
                        ("Codex · progetto", ".codex/config.toml, .agents/skills, .codex/skills (legacy), AGENTS.md"),
                        ("Claude Desktop", "~/Library/Application Support/Claude/claude_desktop_config.json"),
                    ]),
                    .warning("I percorsi di scansione dicono ad AgentDeck cosa cercare: non cambiano la configurazione dei tool. Per cambiare cosa legge davvero Cursor serve la sua impostazione (vedi Domande frequenti)."),
                ]
            )
        case .backup:
            GuideSection(
                title: "Backup e annullamento", symbol: "clock.arrow.circlepath", color: Color(hex: 0x22C55E),
                intro: "Ogni modifica, copia, eliminazione o ripristino salva prima i file toccati in `~/Library/Application Support/AgentDeck/Backups`.",
                blocks: [
                    .steps([
                        "Apri **Impostazioni** (⌘,) › **Backup**.",
                        "Trova l'operazione (es. «Ripristino di fabbrica · Cursor») e premi **Ripristina**.",
                    ]),
                    .bullets([
                        "Prima di ripristinare, lo stato attuale viene a sua volta salvato in un nuovo backup.",
                        "Dalla barra dei menu: **Annulla ultima modifica** ripristina l'ultimo backup.",
                    ]),
                ]
            )
        case .appearance:
            GuideSection(
                title: "Impostazioni", symbol: "gearshape.fill", color: Color(hex: 0x8B5CF6),
                intro: "Le Impostazioni (⌘,) hanno tre schede: Generale, Aspetto e Backup.",
                blocks: [
                    .heading("Generale"),
                    .bullets([
                        "**Lingua**: inglese (predefinita) o italiano. Tutta l'interfaccia, guida compresa, cambia subito.",
                        "**Apri i file con**: l'editor usato da Apri e Apri nell'editor (Cursor, VS Code, Xcode… se installati), o quello di sistema.",
                        "**Barra dei menu**: mostra o nasconde l'icona di AgentDeck in alto.",
                        "**Marketplace**: lo attiva o lo spegne (spento, non usa mai la rete).",
                        "**Aggiornamenti**: controlla automaticamente (una volta al giorno) se c'è una nuova versione di AgentDeck, oppure **Controlla aggiornamenti…** subito (anche dal menu AgentDeck). L'aggiornamento viene scaricato e installato solo dopo la tua conferma.",
                        "**Accesso a GitHub**: mostra quale token viene usato; incolla un token (resta nel Portachiavi) o lascia che AgentDeck usi l'accesso della CLI di GitHub.",
                        "**Fonti delle skill**: i repository GitHub da cui il marketplace legge le skill; **Svuota cache** elimina i dati scaricati.",
                    ]),
                    .heading("Aspetto"),
                    .bullets([
                        "**Tema**: scegli un preset dall'anteprima.",
                        "**Schema**: Sistema (segue il Mac), Chiaro o Scuro (forzato).",
                        "**Densità**: Compatta o Comoda.",
                        "**Riduci trasparenza**: card piene e sfondo senza sfumature.",
                        "**Riduci movimento**: niente animazioni.",
                    ]),
                    .heading("Backup"),
                    .paragraph("Ogni operazione che ha modificato file, con **Ripristina**. Vedi **Backup e annullamento**."),
                ]
            )
        case .menuBar:
            GuideSection(
                title: "Barra dei menu", symbol: "menubar.rectangle", color: Color(hex: 0x14B8A6),
                intro: "L'icona di AgentDeck in alto a destra apre un pannello rapido, anche con la finestra chiusa.",
                blocks: [
                    .bullets([
                        "**Tool**: cosa vede globalmente ogni assistente.",
                        "**Progetti**: clicca per aprire il progetto in AgentDeck.",
                        "**Aggiungi progetto…** e **Aggiorna**.",
                        "**Annulla ultima modifica**: ripristina l'ultimo backup (con conferma).",
                        "**Guida**, **Impostazioni**, **Esci**.",
                    ]),
                    .paragraph("Con la barra dei menu attiva, chiudendo la finestra AgentDeck sparisce anche dal Dock e resta solo qui in alto; riaprendo una finestra l'icona del Dock torna."),
                    .tip("Si attiva e disattiva da Impostazioni › Generale › Barra dei menu."),
                ]
            )
        case .shortcuts:
            GuideSection(
                title: "Scorciatoie", symbol: "keyboard.fill", color: Color(hex: 0x64748B),
                intro: "Le scorciatoie da tastiera.",
                blocks: [
                    .table([
                        ("⌘O", "Aggiungi progetto"),
                        ("⌘R", "Aggiorna (riscansiona tutto)"),
                        ("⌘F", "Cerca nella pagina"),
                        ("⌘[", "Indietro"),
                        ("⌘,", "Impostazioni"),
                        ("⌘?", "Guida (apre l'argomento della pagina corrente)"),
                        ("⌘S", "Salva, nella modalità Modifica dell'anteprima"),
                        ("Invio", "Conferma il bottone principale di un foglio"),
                        ("Esc", "Chiude un foglio o l'anteprima"),
                    ]),
                ]
            )
        case .faq:
            GuideSection(
                title: "Domande frequenti", symbol: "questionmark.bubble.fill", color: Color(hex: 0xF97316),
                intro: "Dubbi comuni.",
                blocks: [
                    .heading("Perché Cursor vede le skill di Claude Code?"),
                    .paragraph("Cursor ha un elenco fisso di cartelle da cui legge le skill. Le sue sono `.cursor/skills` e `.agents/skills` (anche nella cartella Inizio); poi, per compatibilità, `.claude/skills`, `.claude/plugins`, `.codex/skills` e altre. Quelle degli altri tool dipendono da un'unica impostazione di Cursor, attiva di default: **Impostazioni di Cursor › Third-Party Imports › Include Third-Party Plugins, Skills, and Other Configs**. Spegnendola Cursor smette di leggerle (e di importare anche hook e altre configurazioni di Claude Code)."),
                    .heading("Come uso la stessa skill in Claude Code e Cursor senza duplicarla?"),
                    .paragraph("Mettila nella cartella di Claude (`~/.claude/skills` o `.claude/skills` del progetto): con Third-Party Imports attivo la legge anche Cursor. In AgentDeck la sua riga mostra entrambi i tool, Cursor con «compat.». Copiarla anche in `.cursor/skills` creerebbe una seconda copia da tenere allineata."),
                    .heading("Che differenza c'è tra rules, istruzioni e skill?"),
                    .paragraph("Le istruzioni sono caricate sempre, le rules vengono applicate in automatico (a tutti i file o ad alcuni), le skill vengono caricate solo quando l'assistente decide che servono. Vedi **Tipi di elemento**."),
                    .heading("Ho cambiato qualcosa ma il tool non lo vede"),
                    .paragraph("La maggior parte dei tool legge la configurazione all'avvio di una sessione: apri una nuova sessione di Claude Code / Codex, o ricarica la finestra di Cursor. Per i nuovi server MCP può servire riavviare il tool."),
                    .heading("Perché non posso aggiungere un server MCP remoto a Claude Desktop?"),
                    .paragraph("Il file di configurazione di Claude Desktop accetta solo server locali (un comando da eseguire). I server remoti si aggiungono come connettori dalle impostazioni dell'app Claude."),
                    .heading("AgentDeck invia i miei dati da qualche parte?"),
                    .paragraph("No. Tutto viene letto e scritto sul tuo Mac. Le uniche richieste di rete sono quelle del marketplace (elenco delle fonti GitHub e ricerca nel registry MCP), solo con la sua pagina aperta, e il controllo degli aggiornamenti (le GitHub Releases del repository di AgentDeck), che si spegne da Impostazioni › Generale. I token restano nel Portachiavi."),
                    .heading("Perché un elemento compare come «integrata»?"),
                    .paragraph("Fa parte del tool (es. le skill di Cursor in `~/.cursor/skills-cursor`): si può leggere ma non modificare, includere in un ripristino o eliminare."),
                    .heading("Ho eliminato qualcosa per errore"),
                    .paragraph("Impostazioni › Backup › Ripristina sull'operazione, oppure **Ultima modifica › Annulla** dalla barra dei menu."),
                    .heading("Un tool non compare"),
                    .paragraph("AgentDeck rileva Claude Code, Cursor, Codex e Claude Desktop dalle loro cartelle e app. Se ne hai installato uno da poco premi ⌘R."),
                ]
            )
        }
    }
}
