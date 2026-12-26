# App Modal 3D v1.0.1: análisis 3D, modos y sismo en la TI-Nspire CX II CAS

App en Lua, en español, para modelar estructuras 2D y 3D con el touchpad y calcular fuerzas, modos de vibración y
respuesta sísmica. Es independiente de la App Estructural (carpeta `v2/`): se instala en un documento aparte.

![](docs/img/11_edificio.png) ![](docs/img/11_edificio_modo.png) ![](docs/img/12_portico_M.png)
![](docs/img/20_muro_M22.png) ![](docs/img/32_derivas.png) ![](docs/img/39_th.png)

## Qué hace

- **Modelo**: barras, barras de armadura, losas y muros sobre una rejilla de ejes y pisos; apoyos, resortes, rótulas,
  brazos rígidos, pisos rígidos, materiales y secciones propias. Siete plantillas: edificio, pórtico, armadura, parrilla,
  muro de contención, nave industrial y torre.
- **Cargas**: en nudos, barras y láminas, por caso, con combinaciones. Peso propio y masa sísmica a partir de los casos.
- **Estático**: deformada, N, V2, V3, T, M2, M3, reacciones, |u| y esfuerzos de láminas (M11, M22, M12...), P-Delta y
  procedimiento de rigidez paso a paso (k local, giro, Kff, cargas, fuerzas de extremo).
- **Modos**: periodos, formas animadas, masa efectiva y comprobación de Sturm.
- **Sismo**: espectral CQC o SRSS, derivas, cortantes por piso, cortante mínimo; estático equivalente; rigidez lateral
  por pórticos, centro de rigidez y comparación con el modelo 3D.
- **Espectros**: Código Sísmico de Costa Rica 2010 (rev. 2014) y tabla T - Sa propia.
- **Tiempo**: respuesta en el tiempo por piso (PGA, Arias, duración), vibraciones de un grado de libertad y edificio de corte.

Al abrir sale una pantalla de inicio con el nombre, el autor y el logo de Claude. Se cierra sola a los 5 s o con ESC
(`src/ui/inicio.lua`, igual en las tres apps).

## Teclas

| Dibujar | | Resultados | |
|---|---|---|---|
| S / B / K / A / N | seleccionar / barra / barra de armadura / losa o muro / nudo exacto | R o D | deformada |
| P / C / Q | apoyos / cargas / sección | N, V, M, T | diagramas |
| W | seleccionar por tipo | L / F | láminas / reacciones |
| U, supr | deshacer, borrar | O / Z | modos / sismo espectral |
| Y / X / E | vista / secciones reales / encuadrar | TAB, espacio | siguiente caso o modo, animar |

ESC vuelve a dibujar y también cancela un cálculo largo. La guía completa está en la app (tecla H).

## Costa Rica 2010 (rev. 2014)

`C = aef · I · FED / SR`. Los datos son los del documento
([fuente](https://iisee.kenken.go.jp/worldlist/12_CostaRica/CSCR2010-R14.pdf)): aef de la tabla 2.3, I de la 4.1, μ de la
4.3, FED de las tablas E.1 a E.12 (interpolación lineal en T), α de la 7.1 y límites de deriva de la 7.2.
La deriva inelástica es `α · μ · SR · Δe`, con α = 1 en edificios de un piso. FED corresponde a 5 % de amortiguamiento.

La app no revisa irregularidades, no clasifica el sistema estructural ni diseña secciones: esos datos los elige el usuario.

## Límites

- La torsión por el método de pórticos planos difiere cerca de 3 % del modelo 3D en el edificio de ejemplo.
- En muros de láminas, los desplazamientos difieren 1 a 2 % de OpenSees y un periodo hasta 5 %: los elementos son distintos.
- El Código Sísmico nuevo, oficializado en diciembre de 2026, no está incluido.
- El sismo espectral se ve por separado: la app no lo combina con las cargas de gravedad, no aplica la regla del 30 % ni da sus reacciones.
- La excentricidad accidental solo está en el sismo estático equivalente.
- Los factores fR y los casos de techo del código se escriben a mano en las combinaciones.

## Compilar y probar

```bash
apt-get install -y lua5.1                    # y compilar Luna (ndless-nspire/Luna)
LUNA=/ruta/luna python3 -I tools/build.py    # build/App_Modal_3D.tns
bash tools/run_tests.sh                      # todas las pruebas
```

`tests/ref/*.json` guarda resultados de OpenSees; se regeneran con `tools/ref_opensees.py` (requiere `openseespy`).
La organización del código está en [docs/arquitectura.md](docs/arquitectura.md).
