# Baixa a versão publicada do jogo e monta a pasta que o servidor usa.
# Uso: godot --headless --script atualizar.gd -- SITE PASTA
# Última linha da saída: "IGUAL versao", "NOVA versao" ou "ERRO motivo".
extends SceneTree

const PARALELOS := 6

var site := ""
var pasta := ""
var fila: Array = []
var ativos := 0
var erro := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		_fim("ERRO faltam o site e a pasta")
		return
	site = args[0].trim_suffix("/")
	pasta = args[1].trim_suffix("/")
	_rodar()


func _rodar() -> void:
	await process_frame
	var resposta := await _baixar("%s/versao.json?t=%d" % [site, int(Time.get_unix_time_from_system())])
	var m: Variant = JSON.parse_string(resposta.get_string_from_utf8())
	if not (m is Dictionary) or int(m.get("formato", 0)) != 2:
		_fim("ERRO não consegui ler a versão publicada")
		return
	var versao := str(m.versao)
	if RegEx.create_from_string("^\\d+\\.\\d+\\.\\d+$").search(versao) == null:
		_fim("ERRO versão estranha")
		return
	# A marca muda até se a mesma versão for publicada de novo.
	var marca := JSON.stringify(m.arquivos).sha256_text()
	if FileAccess.get_file_as_string(pasta + "/marca.txt") == marca:
		_fim("IGUAL " + versao)
		return
	var novo := pasta + "/jogo-novo"
	OS.execute("rm", ["-rf", novo])
	var elementos := pasta + "/elementos"
	DirAccess.make_dir_recursive_absolute(elementos)
	var usados := {}
	for caminho in m.arquivos:
		var h := str(m.arquivos[caminho])
		if usados.has(h):
			continue
		usados[h] = true
		if h.length() != 64 or not h.is_valid_hex_number() or not m.elementos.has(h):
			_fim("ERRO lista de arquivos inválida")
			return
		if FileAccess.get_sha256(elementos + "/" + h) != h:
			fila.append([h, int(m.elementos[h][0])])
	print("Baixando %d arquivos..." % fila.size())
	for _i in PARALELOS:
		_baixador(elementos)
	while ativos > 0:
		await process_frame
	if not erro.is_empty():
		_fim("ERRO " + erro)
		return
	for caminho in m.arquivos:
		var c := str(caminho)
		if c.is_absolute_path() or ".." in c:
			_fim("ERRO caminho inválido")
			return
		DirAccess.make_dir_recursive_absolute((novo + "/" + c).get_base_dir())
		if DirAccess.copy_absolute(elementos + "/" + str(m.arquivos[caminho]), novo + "/" + c) != OK:
			_fim("ERRO não consegui gravar (disco cheio?)")
			return
	for nome in DirAccess.get_files_at(elementos):
		if not usados.has(nome):
			DirAccess.remove_absolute(elementos + "/" + nome)
	var f := FileAccess.open(pasta + "/marca-nova.txt", FileAccess.WRITE)
	f.store_string(marca)
	f.close()
	_fim("NOVA " + versao)


func _baixador(elementos: String) -> void:
	ativos += 1
	while not fila.is_empty() and erro.is_empty():
		var item: Array = fila.pop_back()
		var h: String = item[0]
		var bom := false
		for tentativa in 3:
			var dados := PackedByteArray()
			if item[1] > 0:
				dados = await _baixar("%s/elementos/%s/%s" % [site, h.left(2), h])
				if not dados.is_empty():
					dados = dados.decompress(item[1], FileAccess.COMPRESSION_ZSTD)
			var f := FileAccess.open(elementos + "/" + h, FileAccess.WRITE)
			if f:
				f.store_buffer(dados)
				f.close()
			bom = FileAccess.get_sha256(elementos + "/" + h) == h
			if bom:
				break
			await create_timer(2.0).timeout
		if not bom:
			erro = "um arquivo não baixou certo"
	ativos -= 1


func _baixar(url: String) -> PackedByteArray:
	var http := HTTPRequest.new()
	http.timeout = 120.0
	root.add_child(http)
	var dados := PackedByteArray()
	if http.request(url) == OK:
		var r: Array = await http.request_completed
		if r[0] == HTTPRequest.RESULT_SUCCESS and r[1] == 200:
			dados = r[3]
	http.queue_free()
	return dados


func _fim(texto: String) -> void:
	print(texto)
	quit(1 if texto.begins_with("ERRO") else 0)
