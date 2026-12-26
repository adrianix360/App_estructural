-- Recorrido de pantallas para test_idioma.lua: recorrer(en, visita) carga la app de cero y llama
-- visita(etiqueta, ops, en_memoria) en cada pantalla. Determinista: sirve para comparar dos pasadas.
return function(mock, en, visita)
  local env = mock.load_app("build/app.lua")
  local ED, H = env.require("ui.modelo_ed"), env.require("ui.herramientas")
  local R, U = env.require("ui.resultados"), env.require("ui.unidades")
  local M, D = env.require("ui.memoria"), env.require("ui.dialogo")
  local VD, CAT, PL = env.require("ui.variable"), env.require("ui.catalogo"), env.require("ui.plantillas")
  local GR = env.require("ui.grilla")
  local function key(k) mock.key(k) end
  local function cerrar() for _ = 1, 8 do if D.activo() then key("escape") end end end
  local function ver(tag) visita(tag, mock.paint(), R.modo == "mem", env) end
  if en then H.set_idioma(true) end
  if en == "ida" then H.set_idioma(false) end      -- ingles y de vuelta: espanol

  -- dialogo abierto: desplaza, recorre opciones, elige cada renglon de un menu (rehaciendo) y valida
  local function explorar(tag, abrir, prof)
    cerrar(); abrir()
    local d = D.activo()
    if not d then ver(tag .. " sin dialogo"); return end
    ver(tag)
    if d.kind == "texto" then
      for k = 1, #d.lineas do key("down"); if k % 8 == 0 then ver(tag .. " texto " .. k) end end
      ver(tag .. " fin")
    elseif d.kind == "menu" then
      local n = #d.items
      for _ = 1, n do key("down"); ver(tag .. " fila") end
      if prof > 0 then
        for k = 1, n do
          local function otra()
            cerrar(); abrir()
            local m = D.activo()
            if m then m.sel = k; key("enter") end
          end
          explorar(tag .. "." .. k, otra, prof - 1)
          cerrar()
        end
      end
    else
      local n = #d.campos
      for i = 1, n do
        local f = D.activo().campos[i]
        if f.tipo == "opcion" then for _ = 1, #f.opciones do key("right"); ver(tag .. " opc") end end
        key("down"); ver(tag .. " campo")
      end
      -- valores no validos, negativos y cero
      for i = 1, n do
        for _, mal in ipairs({ "(", "-5", "0" }) do
          cerrar(); abrir()
          local e = D.activo()
          if e and e.kind == "form" and e.campos[i] and e.campos[i].tipo == "num" then
            e.idx = i; D.asegurar_visible(e)
            for c in mal:gmatch(".") do key(c) end
            key("enter"); ver(tag .. " mal " .. i .. " " .. mal)
            if D.activo() and D.activo() ~= e then ver(tag .. " siguiente") end
          end
        end
      end
      cerrar(); abrir(); key("enter"); ver(tag .. " aceptado")
      if D.activo() and prof > 0 then ver(tag .. " tras aceptar") end
    end
    cerrar()
  end

  ver("inicio"); explorar("inicio", H.preguntar_inicio, 0)
  cerrar(); ver("vacio")
  H.set_tool("sel")

  local function portal() cerrar(); H.ejemplo("Portal"); H.set_tool("sel") end
  portal()
  for _, mn in ipairs(mock.toolpalette_menu) do
    for i = 2, #mn do
      local nom, fn = mn[i][1], mn[i][2]
      if not nom:find("Language") then
        portal(); explorar("menu " .. mn[1] .. "/" .. i, function() portal(); fn() end, 1)
        cerrar(); ver("tras " .. mn[1] .. "/" .. i)
      end
    end
  end
  portal(); explorar("ayuda", H.ayuda, 0); explorar("acerca", H.acerca, 0); explorar("leyenda", H.leyenda, 0)

  -- dialogos de edicion
  local function barra(e) portal(); H.sel = { t = "barra", i = e } end
  explorar("barra", function() barra(2); H.editar() end, 0)
  explorar("nodo", function() portal(); H.sel = { t = "nodo", i = 2 }; H.editar() end, 0)
  explorar("coordenadas", function() portal(); H.dialogo_coordenadas() end, 0)
  explorar("coordenadas A", function() portal(); H.set_tool("barra"); H.dialogo_coordenadas() end, 0)
  explorar("props", function() portal(); H.props_globales() end, 0)
  explorar("apoyo", function() portal(); H.menu_apoyo(1) end, 2)
  explorar("apoyo libre", function() portal(); H.menu_apoyo(2) end, 1)
  explorar("carga barra nueva", function()
    portal(); ED.hacer(function(m) m.barras[2].cargas = {}; return true end); H.menu_carga_barra(2) end, 1)
  explorar("carga barra", function() portal(); H.menu_carga_barra(2) end, 3)
  explorar("carga nodo", function() portal(); H.dialogo_carga_nodo(2) end, 1)
  explorar("carga nodo nueva", function() portal(); H.dialogo_carga_nodo(3) end, 0)
  local todas = {
    { t = "P", a = 1, p = -5, dir = "GY" }, { t = "P", a = 1, p = 5, dir = "GX" }, { t = "P", a = 1, p = 5, dir = "L" },
    { t = "P", a = 1, p = 5, dir = "LX" }, { t = "M", a = 1, m = 4 }, { t = "M", a = 1, m = -4 },
    { t = "w", a = 0, b = 2, w1 = -3, w2 = -6, dir = "GY" }, { t = "w", a = 0, b = 2, w1 = 3, w2 = 3, dir = "GY" },
    { t = "w", a = 0, b = 2, w1 = -3, w2 = -3, dir = "GX" }, { t = "T", du = 20, dg = 5, alfa = 1.2e-5, h = 0.3 },
    { t = "Pi", a = 1, p = 6, ang = -60 }, { t = "wp", a = 0, b = 2, w1 = -3, w2 = -5, proy = "H" },
    { t = "wp", a = 0, b = 2, w1 = 3, w2 = 3, proy = "V" }, { t = "m", a = 0, b = 2, m = 3 },
    { t = "m", a = 0, b = 2, m = -3 }, { t = "err", d = 0.004 }, { t = "err", d = -0.004 },
  }
  local function cargado()
    portal()
    ED.hacer(function(m)
      m.barras[2].cargas = {}
      for i, c in ipairs(todas) do m.barras[2].cargas[i] = ED.copiar(c) end
      return true
    end)
  end
  explorar("lista de cargas", function() cargado(); H.menu_carga_barra(2) end, 0)
  for k = 1, #todas do
    explorar("editar carga " .. k, function()
      cargado(); H.menu_carga_barra(2); D.activo().sel = k + 1; key("enter"); key("1") end, 0)
  end
  cargado(); H.resolver(); cerrar(); for _, v in ipairs({ "reac", "N", "V", "M", "def", "tabla", "ecs" }) do
    R.set_vista(v); ver("todas las cargas " .. v) end
  R.set_vista("mem"); M.fijar_metodo("rigidez"); ver("todas mem")
  portal()
  for _, c in ipairs(todas) do ED.hacer(function(m) m.barras[1].cargas = { ED.copiar(c) }; return true end) end

  for _, id in ipairs({ "viga", "portico", "cercha", "arco" }) do
    explorar("plantilla " .. id, function() portal(); PL.abrir(id) end, 0)
  end
  explorar("plantilla grande", function()
    portal(); PL.abrir("portico"); local d = D.activo()
    d.campos[1].buf, d.campos[2].buf = "20@4", "20@3"; key("enter") end, 1)
  explorar("catalogo", function() portal(); CAT.abrir({}, function() end) end, 1)
  explorar("grilla", function() portal(); GR.abrir() end, 0)
  explorar("variable", function() cerrar(); H.ejemplo("Viga apoyada"); VD.abrir(1) end, 1)
  explorar("variable grande", function()
    cerrar(); H.ejemplo("Viga apoyada"); VD.abrir(1); key("1"); local d = D.activo()
    for _, f in ipairs(d.campos) do if f.id == "n" then f.buf = "16" end end
  end, 0)

  -- barra de estado y avisos de la interfaz
  portal(); H.set_tool("sel")
  local function v(t) ver("estado " .. t) end
  H.sel = { t = "nodo", i = 2 }; H.msg = nil; v("nodo"); key("m"); v("moviendo"); key("escape"); v("cancelado")
  key("m"); mock.move(120, 90); mock.click(120, 90); v("movido"); portal()
  H.sel = { t = "barra", i = 1 }; H.msg = nil; v("barra")
  key("k"); v("modo barra"); key("enter"); v("aplicado"); key("k"); v("modo marco")
  H.sel = { t = "barra", i = 1 }; key("delete"); v("borrada"); H.sel = { t = "nodo", i = 1 }; key("delete"); v("nodo borrado")
  key("delete"); v("nada"); H.editar(); v("sin sel"); key("m"); v("sin nodo")
  for _ = 1, 3 do key("u"); v("deshecho") end; key("y"); v("rehecho")
  portal(); H.msg = nil; mock.move(100, 100); v("puntero"); key("g"); v("rejilla"); key("g"); v("rejilla si")
  for _ = 1, 5 do key("j"); v("snap"); H.msg = nil; mock.move(101, 101); v("snap libre") end
  H.toggle_snap_grilla(); v("grilla no"); H.toggle_snap_grilla(); v("grilla si")
  for _ = 1, 4 do key("q"); v("unidades"); H.msg = nil; v("unidades estado") end
  key("0"); v("def"); H.toggle_def(); v("def"); H.toggle_def(); v("def")
  H.convertir_todo("cercha"); v("convertir"); H.convertir_todo("cercha"); v("ya"); H.convertir_todo("marco"); v("marco")
  GR.abrir(); key("enter"); v("grilla lista"); H.msg = nil; mock.move(100, 100); v("en grilla")
  H.set_tool("nodo"); H.msg = nil; mock.move(60, 180); v("cruce"); H.toggle_snap_grilla(); v("grilla no")
  GR.abrir(); if D.activo() then D.activo().campos[5].opt = 2; ver("quitar grilla"); key("enter") end; v("sin grilla")
  H.nuevo(); v("nuevo")
  for _, t in ipairs({ "sel", "nodo", "barra", "apoyo", "carga" }) do H.set_tool(t); H.msg = nil; v(t) end
  H.convertir_todo("cercha"); v("sin barras"); H.resolver(); v("sin resolver"); H.buscar_x(); ver("buscar nada"); cerrar()
  H.set_tool("apoyo"); mock.click(150, 110); v("apoyo vacio"); H.set_tool("carga"); mock.click(150, 110); v("carga vacio")
  H.set_tool("barra"); mock.click(90, 120); v("nodo A"); mock.click(90, 120); v("inicio"); mock.click(200, 120); v("creada")
  mock.click(90, 120); mock.click(90, 120); v("repetida"); key("escape"); v("fin cadena")
  H.set_tool("barra"); mock.click(90, 120); mock.click(200, 120); v("ya parte"); key("escape")
  H.set_tool("nodo"); mock.click(145, 120); v("divide"); mock.click(91, 120); v("cerca"); mock.click(60, 60); v("nodo creado")
  H.set_tool("sel"); mock.click(60, 60); v("seleccionado"); H.resolver(); v("nodo suelto"); ver("error suelto"); cerrar()

  -- mensajes compuestos que solo salen en casos concretos
  H.nuevo(); H.set_modo("cercha"); v("modo"); H.set_tool("barra"); H.msg = nil; v("cercha A")
  mock.click(90, 120); H.msg = nil; v("cercha B"); mock.click(200, 120); H.convertir_todo("marco"); v("una a marco")
  H.convertir_todo("cercha"); v("una a cercha")
  H.set_tool("nodo"); mock.click(145, 120); v("divide articuladas")
  H.sel = { t = "barra", i = 1 }; H.pend = nil; H.set_modo("portico"); key("enter"); v("ahora marco")
  H.set_modo("cercha"); H.set_modo("portico"); v("serán marco")
  H.set_tool("barra"); mock.click(90, 180); H.msg = nil; v("marco B"); H.dialogo_coordenadas(); ver("coord B"); cerrar()
  portal(); H.menu_snap(); ver("snap"); key("6"); v("pegar no"); H.menu_snap(); ver("snap no"); cerrar()
  GR.abrir(); key("enter"); H.toggle_snap_grilla(); v("sin pegar"); H.toggle_snap_grilla(); v("pegar")
  portal(); H.set_cortante(true); H.sel = { t = "barra", i = 2 }; explorar("barra cortante", function() H.sel = { t = "barra", i = 2 }; H.editar() end, 0)
  H.set_cortante(false)
  for _, sec in ipairs({ "Caja 10x20x1", "Circ 20" }) do
    portal(); ED.hacer(function(m) m.barras[2].sec = sec; return true end)
    H.sel = { t = "barra", i = 2 }; H.editar(); for _ = 1, 9 do key("down") end; ver("barra con " .. sec); cerrar()
  end
  portal()
  for _, c in ipairs({ { p = 5, ang = 30, fx = 0, fy = 0, mz = 2 }, { p = -5, ang = 30, fx = 0, fy = 0, mz = 2 } }) do
    ED.hacer(function(m) m.nodos[2].carga = c; return true end); H.dialogo_carga_nodo(2); ver("nodal polar"); cerrar()
  end
  for _, dir in ipairs({ "GY", "GX", "L" }) do
    for _, val in ipairs({ -4, 4 }) do
      ED.hacer(function(m) m.barras[2].cargas = { { t = "P", a = 1, p = val, dir = dir },
        { t = "w", a = 0, b = 2, w1 = val, w2 = val, dir = dir } }; return true end)
      H.menu_carga_barra(2); ver("cargas " .. dir .. val); cerrar()
    end
  end
  portal(); PL.abrir("portico"); local dp = D.activo()
  for _, f in ipairs(dp.campos) do if f.id == "destino" then f.opt = 2 end end
  key("enter"); v("agregada"); cerrar()
  H.ejemplo("Viga apoyada"); ED.hacer(function(m)
    local b = ED.copiar(m.barras[1]); b.rel, b.EI = true, 1; m.nodos[3] = { x = 9, y = 0 }
    b.ni, b.nj = 2, 3; m.barras[2] = b; return true end)
  H.resolver(); v("mezcla"); ver("mezcla aviso"); cerrar()
  cerrar(); H.ejemplo("Viga apoyada"); VD.abrir(1); key("1")
  if D.activo() then
    for _, f in ipairs(D.activo().campos) do if f.id == "n" then f.buf = "16" end end
  end
  ver("variable 16"); cerrar()
  portal(); ED.hacer(function(m) m.nodos[1].apoyo = { uy = true, ang = 30 }; m.nodos[4].apoyo = { ux = true, uy = true, rz = true }
    m.nodos[2].carga = { fx = -30, fy = 20, mz = 0 }; return true end)
  H.resolver(); cerrar(); R.set_vista("tabla"); for _ = 1, 6 do ver("tabla inclinado"); for _ = 1, 6 do key("down") end end
  R.set_vista("reac"); mock.move(20, 180); ver("inclinado reac")

  -- guardar, abrir, borrar (nombres del usuario)
  portal(); explorar("abrir sin", H.abrir, 0); H.borrar_guardado(); v("sin guardados")
  H.guardar_como(); ver("guardar"); for c in ("Tabla nodo"):gmatch(".") do key(c) end; ver("guardar escrito")
  key("enter"); v("guardado"); H.guardar_como(); for c in ("Tabla nodo"):gmatch(".") do key(c) end; key("enter"); v("reemplazado")
  H.abrir(); ver("abrir"); key("enter"); v("abierto")
  H.borrar_guardado(); ver("borrar"); key("enter"); ver("confirmar"); key("2"); v("borrado")

  -- mensajes del editor y del nucleo, tal como llegan a la pantalla
  portal()
  local function msg(a, b) if type(b) == "string" then H.aviso(b, true); ver("msg " .. b); D.aviso(b); ver("aviso " .. b); cerrar() end end
  local m = ED.m
  local b1 = ED.copiar(m.barras[1])
  msg(ED.set_grilla({}, { 1 }, { 1 }, 1e99, 0)); msg(ED.set_grilla({}, { -1 }, { 1 }, 0, 0))
  msg(ED.set_grilla({}, { 1e9 }, { 1 }, 0, 0)); msg(ED.quitar_grilla({ nodos = {} }))
  msg(ED.agregar_nodo(m, 1e99, 0)); msg(ED.mover_nodo(m, 99, 0, 0)); msg(ED.mover_nodo(m, 1, 0 / 0, 0))
  msg(ED.mover_nodo(m, 1, 1e99, 0)); msg(ED.mover_nodo(m, 1, m.nodos[2].x, m.nodos[2].y)); msg(ED.borrar_nodo(m, 99))
  msg(ED.agregar_barra(m, 1, 99)); msg(ED.agregar_barra(m, 1, 1)); msg(ED.agregar_barra(m, 1, 2))
  msg(ED.borrar_barra(m, 99))
  for _, c in ipairs({ { t = "P", a = 99, p = 1, dir = "GY" }, { t = "P", a = 1, p = 0, dir = "GY" },
      { t = "P", a = 1, p = 1, dir = "Q" }, { t = "P", p = 1, dir = "GY" }, { t = "M", a = 99, m = 1 },
      { t = "M", a = 1, m = 0 }, { t = "Pi", a = 99, p = 1, ang = 0 }, { t = "Pi", a = 1, p = 0, ang = 0 },
      { t = "Pi", a = 1, p = 1, ang = 999 }, { t = "w", a = 0, b = 99, w1 = 1, w2 = 1, dir = "GY" },
      { t = "w", a = 2, b = 1, w1 = 1, w2 = 1, dir = "GY" }, { t = "w", a = 0, b = 1, w1 = 0, w2 = 0, dir = "GY" },
      { t = "m", a = 0, b = 1, m = 0 }, { t = "err", d = 0 }, { t = "err", d = 99 },
      { t = "wp", a = 0, b = 1, w1 = 1, w2 = 1, proy = "Q" }, { t = "wp", a = 0, b = 1, w1 = 1, w2 = 1, proy = "H" },
      { t = "wp", a = 0, b = 1, w1 = 1, w2 = 1, proy = "V" }, { t = "T", du = 1, dg = 0, alfa = 0 },
      { t = "T", du = 0, dg = 0, alfa = 1 }, { t = "T", du = 0, dg = 1, alfa = 1, h = 0 }, { t = "zz" } }) do
    msg(ED.agregar_carga_barra(m, 1, c)); msg(ED.agregar_carga_barra(m, 2, c))
  end
  msg(ED.agregar_carga_barra(m, 99, todas[1])); msg(ED.borrar_carga_barra(m, 1, 99))
  msg(ED.reemplazar_carga_barra(m, 1, 99, todas[1])); msg(ED.dividir_barra(m, 99, 1))
  msg(ED.dividir_barra(m, 1, 99)); msg(ED.dividir_barra(m, 1, 1e-9))
  msg(ED.set_datos_cortante(b1, 2, 0, 0)); msg(ED.set_datos_cortante(b1, 0, 0.9, 0)); msg(ED.set_datos_cortante(b1, 0, 0, -1))
  msg(ED.set_rodillo_inclinado(m, 99, 0)); msg(ED.set_rodillo_inclinado(m, 1, 0 / 0))
  msg(ED.set_asentamiento_inclinado(m, 1, 0)); msg(ED.set_resorte(m, 99, 1, 0, 0)); msg(ED.set_resorte(m, 1, -1, 0, 0))
  msg(ED.set_resorte(m, 2, 0, 0, 0)); msg(ED.set_asentamiento(m, 2, 0, 0, 0)); msg(ED.set_apoyo_tipo(m, 99, "libre"))
  msg(ED.guardar_como("")); msg(ED.guardar_como("abcdefghijklmnopq")); msg(ED.abrir("Nodo")); msg(ED.borrar_guardado("x"))
  msg(ED.ejemplo("x")); msg(ED.deshacer and nil)
  msg(ED.normalizar(7)); msg(ED.normalizar({ nodos = { {} }, barras = {} }))
  msg(ED.normalizar({ nodos = {}, barras = { {} } }))
  local TP = env.require("core.plantillas")
  for _, t in ipairs({ "", "a", "-1", "0", "2.5@3", "3x5", "1e9", "1@1@1", "1000@1" }) do msg(TP.leer_lista(t, "X")) end

  -- modelos inestables o con errores de datos
  local function base(mod)
    cerrar(); H.nuevo(); cerrar()
    ED.hacer(function(mm)
      mm.nodos[1] = { x = 0, y = 0 }; mm.nodos[2] = { x = 4, y = 0 }
      mm.barras[1] = { ni = 1, nj = 2, E = 2e8, A = 0.01, I = 1e-4, tipo = "portico", cargas = {} }
      mod(mm)
      return true
    end)
    H.resolver()
  end
  local function fija(mm) mm.nodos[1].apoyo = { ux = true, uy = true, rz = true } end
  local casos = {
    function() end,
    function(mm) mm.nodos[1].apoyo = { uy = true }; mm.nodos[2].apoyo = { uy = true } end,
    function(mm) fija(mm); mm.nodos[3] = { x = 1, y = 1 } end,
    function(mm) fija(mm); mm.barras[1].rot_i, mm.barras[1].rot_j = true, true; mm.nodos[2].carga = { fx = 0, fy = 0, mz = 1 } end,
    function(mm) mm.nodos[1].apoyo = { ux = true, uy = true }; mm.nodos[2].carga = { fx = 0, fy = -1, mz = 0 } end,
    function(mm) fija(mm); mm.barras[1].EI, mm.barras[1].rel = 1, true; mm.nodos[1].apoyo.dy = 0.01 end,
    function(mm) fija(mm); mm.barras[1].rot_j = true; mm.nodos[2].carga = { fx = 0, fy = -1, mz = 0 } end,
    function(mm) fija(mm); mm.nodos[2].apoyo = { uy = true } end,
    function(mm) mm.nodos[1].apoyo = { ux = true, uy = true }; mm.nodos[2].apoyo = { uy = true, ang = 30 }
      mm.nodos[2].carga = { fx = 1, fy = -2, mz = 0 } end,
  }
  for i, c in ipairs(casos) do
    base(c); ver("caso " .. i .. " estructura"); cerrar()
    for _, vi in ipairs({ "reac", "def", "tabla", "ecs", "mem" }) do R.set_vista(vi); ver("caso " .. i .. " " .. vi) end
    cerrar(); H.buscar_x(); ver("caso " .. i .. " buscar"); cerrar()
  end

  -- Diagramas: vistas, cursor, buscar
  for _, ej in ipairs(ED.ejemplos) do
    cerrar(); H.ejemplo(ej); H.resolver(); cerrar(); ver(ej .. " resuelto")
    for _, vi in ipairs({ "reac", "N", "V", "M", "def", "tabla", "ecs" }) do
      R.set_vista(vi); H.msg = nil; ver(ej .. " " .. vi)
      if vi == "tabla" or vi == "ecs" then
        for _ = 1, 5 do for _ = 1, 8 do key("down") end; ver(ej .. " " .. vi) end
        key("right"); ver(ej .. " " .. vi)
      else
        for _ = 1, 3 do key("right"); ver(ej .. " cursor " .. vi) end
        key("up"); ver(ej .. " cursor " .. vi); key("escape"); mock.move(150, 120); ver(ej .. " puntero " .. vi)
        for i = 1, #ED.m.nodos do
          local V = env.require("ui.vista")
          local x, y = V.a_pantalla(ED.m.nodos[i].x, ED.m.nodos[i].y)
          mock.move(math.floor(x), math.floor(y)); ver(ej .. " nodo " .. vi)
        end
        mock.move(3, 100)
      end
    end
    R.set_vista("def"); key("0"); ver(ej .. " real"); key("0"); ver(ej .. " ampliada")
  end
  cerrar(); H.ejemplo("Viga continua"); H.resolver(); R.set_vista("V")
  local UB = env.require("ui.buscar")
  explorar("buscar", function() cerrar(); R.set_vista("V"); H.buscar_x() end, 0)
  for _, q in ipairs({ { "V", 0 }, { "M", 0 }, { "V", 999 }, { "M", -5 }, { "th", 0 }, { "y", 0 }, { "N", 0 } }) do
    for _, br in ipairs({ false, 1 }) do
      cerrar(); R.set_vista("V"); UB.buscar(q[1], q[2], br or nil); ver("buscar " .. q[1] .. q[2])
      if D.activo() and D.activo().kind == "menu" then
        local n = #D.activo().items
        for k = 1, math.min(n, 3) do
          cerrar(); UB.buscar(q[1], q[2], br or nil); D.activo().sel = k; key("enter"); ver("ir " .. q[1] .. k)
        end
      end
    end
  end
  cerrar(); H.ejemplo("Cercha"); H.resolver(); cerrar(); R.set_vista("N"); ver("cercha N")
  H.set_cortante(true); H.ejemplo("Portal"); H.set_cortante(true); H.resolver(); cerrar()
  for _, vi in ipairs({ "M", "def", "tabla", "ecs" }) do R.set_vista(vi); ver("timo " .. vi) end

  -- Memoria: botones, estado, menus, opciones, indice y CAS
  for _, ej in ipairs({ "Viga continua", "Portal", "Cercha", "Viga apoyada" }) do
    cerrar(); H.ejemplo(ej); H.resolver(); cerrar(); R.set_vista("mem")
    for i = 1, #M.METODOS do
      cerrar(); M.elegir_metodo(i); H.msg = nil; ver(ej .. " met " .. i)
      local d = M.documento()
      if ej == "Portal" then
        for c = 1, d and #d.caps or 0 do M.ir_cap(c); for _ = 1, 3 do for _ = 1, 9 do key("down") end; ver("cap") end end
        M.ir_cap(1)
      end
      if M.hay_opciones() then explorar(ej .. " opciones " .. i, function() M.menu_opciones() end, 2) end
      H.comprobar_cas(); ver(ej .. " cas " .. i)
    end
    M.elegir_metodo(1); explorar(ej .. " indice", M.indice, 0); explorar(ej .. " metodos", M.menu_metodo, 0)
  end
  mock.set_cas("simult")
  cerrar(); H.ejemplo("Viga continua"); H.resolver(); R.set_vista("mem"); M.fijar_metodo("rigidez"); ver("con CAS")
  H.comprobar_cas(); ver("cas si"); R.set_vista("ecs"); ver("ecs cas")
  mock.set_cas("error"); R.set_vista("mem"); M.invalidar(); H.comprobar_cas(); ver("cas error")
  mock.set_cas(nil)
  return env
end
