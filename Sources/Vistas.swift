import SwiftUI
import AppKit

/// El panel que se abre desde la barra de menús.
struct Panel: View {
    @ObservedObject var m: Modelo
    var cerrar: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            cabecera
            if m.viendoAjustes {
                Ajustes(m: m).transition(.opacity.combined(with: .move(edge: .trailing)))
            } else {
                contenido.transition(.opacity.combined(with: .move(edge: .leading)))
            }
        }
        .padding(14)
        .frame(width: 392)
    }

    private var cabecera: some View {
        HStack(spacing: 8) {
            Latido()
            VStack(alignment: .leading, spacing: 0) {
                Text("Pulso").font(.headline)
                Text("Encendido hace \(duracion(tiempoEncendido()))")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                withAnimation(.snappy) { m.viendoAjustes.toggle() }
            } label: {
                Image(systemName: m.viendoAjustes ? "xmark" : "gearshape")
                    .frame(width: 22, height: 22)
            }
            .buttonStyle(.borderless)
            .help(m.viendoAjustes ? "Volver" : "Ajustes")
        }
    }

    private var contenido: some View {
        let l = m.lectura
        return VStack(alignment: .leading, spacing: 12) {
            if !UserDefaults.standard.bool(forKey: "bienvenida") {
                Bienvenida()
            }

            Picker("Gráficos", selection: $m.rango) {
                ForEach(Rango.allCases) { Text($0.texto).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            Grid(horizontalSpacing: 10, verticalSpacing: 10) {
                GridRow {
                    Tarjeta(titulo: "CPU", simbolo: "cpu", valor: porcentaje(l.cpu), color: .green,
                            series: [m.serie { $0.cpu }], maximo: 1, capacidad: m.capacidad, fin: m.fin) {
                        Nucleos(valores: l.nucleos)
                        Text("Apps \(porcentaje(l.cpuUsuario)) · Sistema \(porcentaje(l.cpuSistema))")
                    }
                    Tarjeta(titulo: "Memoria", simbolo: "memorychip", valor: porcentaje(l.memFraccion),
                            color: colorPresion(l.presion), series: [m.serie { $0.memFraccion }], maximo: 1, capacidad: m.capacidad, fin: m.fin) {
                        Text("\(bytes(l.memUsada)) de \(bytes(l.memTotal))")
                        Text("Presión \(l.presion.texto)" + (l.swap > 0 ? " · swap \(bytes(l.swap))" : ""))
                    }
                }
                GridRow {
                    Tarjeta(titulo: "Red", simbolo: "network", valor: "↓ " + velocidad(l.bajada), color: .blue,
                            series: [m.serie { $0.bajada }, m.serie { $0.subida }], maximo: nil,
                            capacidad: m.capacidad, fin: m.fin, colorSegundo: .orange) {
                        Text("↑ \(velocidad(l.subida))").foregroundStyle(.orange)
                        Text("Wi‑Fi y Ethernet")
                    }
                    Tarjeta(titulo: "Disco", simbolo: "internaldrive", valor: espacio(l.discoLibre) + " libres",
                            color: .purple, series: [m.serie { $0.lectura }, m.serie { $0.escritura }], maximo: nil,
                            capacidad: m.capacidad, fin: m.fin, colorSegundo: .pink) {
                        Barra(fraccion: l.discoFraccionUsada, color: .purple)
                        Text("Lee \(velocidad(l.lectura)) · escribe \(velocidad(l.escritura))")
                    }
                }
            }
            .id(m.rango)   // al cambiar de rango, los gráficos se funden en vez de saltar
            .animation(.easeInOut(duration: 0.3), value: m.rango)

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    if let g = l.gpu {
                        Chip(simbolo: "cube.transparent", color: g > 0.85 ? .orange : .teal, texto: "GPU \(porcentaje(g))")
                            .help("Uso de la tarjeta gráfica: juegos, vídeo, efectos y algunas apps de IA.")
                    }
                    Chip(simbolo: "thermometer.medium", color: colorTermico(l.termico), texto: "Temperatura: \(textoTermico(l.termico))")
                        .help("macOS no deja leer los grados sin permisos especiales. Este es su propio aviso: si sube, el Mac va más lento para enfriarse.")
                }
                if let b = l.bateria {
                    HStack(spacing: 8) {
                        Chip(simbolo: simboloBateria(b), color: b.porcentaje <= 20 && !b.enchufado ? .red : .green, texto: textoBateria(b))
                        if let s = b.salud {
                            Chip(simbolo: "heart.fill", color: colorSalud(s), texto: textoSalud(b))
                                .help("Capacidad que le queda a la batería frente a la de fábrica. Por debajo del 80 %, Apple recomienda cambiarla.")
                        }
                    }
                }
            }

            Divider()

            HStack {
                Text("Lo que más gasta").font(.subheadline.weight(.semibold))
                Spacer()
                Picker("Ordenar por", selection: $m.orden) {
                    ForEach(Orden.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 150)
            }

            VStack(spacing: 2) {
                let filas = m.masGastan
                let tope = max(filas.map { m.orden == .cpu ? $0.cpu : Double($0.memoria) }.max() ?? 1, 0.0001)
                ForEach(filas) { g in
                    Fila(g: g, orden: m.orden, tope: tope)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
                .animation(.snappy(duration: 0.45), value: m.orden)
                if filas.isEmpty {
                    Text("Midiendo…").foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.vertical, 8)
                }
            }
            Text("Pasa el ratón por una app para cerrarla o forzar su cierre. Los procesos del sistema están en el Monitor de Actividad.")
                .font(.caption2).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Divider()

            HStack {
                Button("Monitor de Actividad") {
                    NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app"))
                    cerrar()
                }
                Spacer()
                Button("Salir de Pulso") { NSApp.terminate(nil) }
            }
            .buttonStyle(.borderless)
            .font(.callout)
        }
    }
}

struct Bienvenida: View {
    @StateObject private var visible = Caja(true)
    var body: some View {
        if visible.valor {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "menubar.arrow.up.rectangle").font(.title2).foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Pulso vive en la barra de menús").font(.callout.weight(.semibold))
                    Text("Arriba ves la CPU y la memoria. Haz clic ahí cuando el Mac vaya lento para ver qué app lo está frenando. Elige qué mostrar en ⚙︎.")
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Button {
                    UserDefaults.standard.set(true, forKey: "bienvenida")
                    withAnimation { visible.valor = false }
                } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                .buttonStyle(.borderless)
                .help("Entendido")
            }
            .padding(10)
            .background(.tint.opacity(0.1), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }
}

/// El logo: un latido que se dibuja solo, con un brillo, cada vez que abres el panel (y si haces clic en él).
struct Latido: View {
    @StateObject private var trazo = Caja(0.0)
    @StateObject private var brillo = Caja(0.0)
    @StateObject private var latiendo = Caja(false)

    var body: some View {
        ZStack {
            // El brillo (un desenfoque) solo existe mientras late: dibujarlo siempre gastaría procesador.
            if latiendo.valor {
                FormaLatido().trim(from: 0, to: trazo.valor)
                    .stroke(.green, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                    .blur(radius: 4)
                    .opacity(0.35 + 0.65 * brillo.valor)
            }
            FormaLatido().trim(from: 0, to: trazo.valor)
                .stroke(.green, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        }
        .frame(width: 28, height: 22)
        .contentShape(Rectangle())
        .onAppear(perform: latir)
        .onTapGesture(perform: latir)
        .help("Pulso")
    }

    private func latir() {
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { trazo.valor = 1; return }
        trazo.valor = 0
        brillo.valor = 0
        latiendo.valor = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { latiendo.valor = false }
        DispatchQueue.main.async {
            withAnimation(.easeInOut(duration: 0.9)) { trazo.valor = 1 }
            withAnimation(.easeOut(duration: 0.25).delay(0.35)) { brillo.valor = 1 }
            withAnimation(.easeIn(duration: 0.8).delay(0.7)) { brillo.valor = 0 }
        }
    }
}

/// La línea de un electrocardiograma: plano, onda pequeña, pico, valle y plano otra vez.
struct FormaLatido: Shape {
    func path(in r: CGRect) -> Path {
        let puntos: [(Double, Double)] = [
            (0, 0.55), (0.22, 0.55), (0.30, 0.42), (0.37, 0.55), (0.44, 0.55),
            (0.52, 0.0), (0.62, 1.0), (0.70, 0.40), (0.76, 0.55), (1, 0.55),
        ]
        var p = Path()
        p.addLines(puntos.map { CGPoint(x: r.minX + r.width * $0.0, y: r.minY + r.height * $0.1) })
        return p
    }
}

// MARK: - Tarjetas

struct Tarjeta<Detalle: View>: View {
    let titulo: String
    let simbolo: String
    let valor: String
    let color: Color
    let series: [[Double]]
    let maximo: Double?
    let capacidad: Int
    let fin: Double
    var colorSegundo: Color = .orange
    @ViewBuilder var detalle: () -> Detalle

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: simbolo).foregroundStyle(color)
                Text(titulo).foregroundStyle(.secondary)
            }
            .font(.caption.weight(.semibold))
            NumeroAnimado(texto: valor, fuente: .grande)

            let tope = maximo ?? max(series.flatMap { $0 }.max() ?? 1, 1)
            ZStack {
                if series.count > 1 {
                    Grafica(valores: series[1], maximo: tope, capacidad: capacidad, fin: fin, color: colorSegundo, relleno: false)
                }
                Grafica(valores: series[0], maximo: tope, capacidad: capacidad, fin: fin, color: color, relleno: true)
            }
            .frame(height: 40)
            VStack(alignment: .leading, spacing: 3) { detalle() }
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// Un gráfico de área: el valor más reciente entra por la derecha y la línea se desliza hacia la izquierda.
/// Se dibuja con Core Animation: macOS anima el deslizamiento por su cuenta, sin gastar procesador de Pulso.
struct Grafica: NSViewRepresentable {
    let valores: [Double]
    let maximo: Double
    let capacidad: Int
    let fin: Double
    let color: Color
    var relleno = true

    func makeNSView(context: Context) -> VistaGrafica { VistaGrafica() }

    func updateNSView(_ v: VistaGrafica, context: Context) {
        v.actualizar(valores: valores, maximo: maximo, capacidad: capacidad, fin: fin,
                     color: NSColor(color), relleno: relleno)
    }
}

final class VistaGrafica: NSView {
    private let linea = CAShapeLayer()
    private let degradado = CAGradientLayer()
    private let mascara = CAShapeLayer()
    private var anterior: (fin: Double, maximo: Double, cuenta: Int)?
    private var datos: (valores: [Double], maximo: Double, capacidad: Int, fin: Double)?

    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = true
        linea.fillColor = nil
        linea.lineWidth = 1.5
        linea.lineCap = .round
        linea.lineJoin = .round
        degradado.mask = mascara
        layer?.addSublayer(degradado)
        layer?.addSublayer(linea)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        let escala = window?.backingScaleFactor ?? 2
        [linea, mascara, degradado].forEach { $0.contentsScale = escala }
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        degradado.frame = bounds
        mascara.frame = bounds
        linea.frame = bounds
        if let d = datos {
            linea.path = camino(d.valores, d.maximo, d.capacidad, d.fin, d.fin, cerrado: false)
            mascara.path = camino(d.valores, d.maximo, d.capacidad, d.fin, d.fin, cerrado: true)
        }
        CATransaction.commit()
    }

    func actualizar(valores: [Double], maximo: Double, capacidad: Int, fin: Double, color: NSColor, relleno: Bool) {
        datos = (valores, maximo, capacidad, fin)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        linea.strokeColor = color.cgColor
        degradado.isHidden = !relleno
        degradado.colors = [color.withAlphaComponent(0.35).cgColor, color.withAlphaComponent(0.03).cgColor]
        layer?.backgroundColor = valores.count < 2 ? color.withAlphaComponent(0.08).cgColor : nil

        let nuevoLinea = camino(valores, maximo, capacidad, fin, fin, cerrado: false)
        let nuevoRelleno = camino(valores, maximo, capacidad, fin, fin, cerrado: true)

        // Desde dónde se anima: los datos nuevos dibujados como estaban antes (un paso a la derecha
        // y con la escala anterior). Así cada punto se mueve a su sitio sin saltos.
        if let a = anterior, bounds.width > 0, valores.count > 1,
           fin != a.fin || maximo != a.maximo,
           fin == 0 || fin - a.fin == 1,
           !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            let finAntes = fin == 0 ? 0 : a.fin
            animar(linea, desde: camino(valores, a.maximo, capacidad, fin, finAntes, cerrado: false), hasta: nuevoLinea)
            animar(mascara, desde: camino(valores, a.maximo, capacidad, fin, finAntes, cerrado: true), hasta: nuevoRelleno)
        }
        linea.path = nuevoLinea
        mascara.path = nuevoRelleno
        CATransaction.commit()
        anterior = (fin, maximo, valores.count)
    }

    private func animar(_ capa: CAShapeLayer, desde: CGPath, hasta: CGPath) {
        let a = CABasicAnimation(keyPath: "path")
        a.fromValue = desde
        a.toValue = hasta
        a.duration = 0.45
        a.timingFunction = CAMediaTimingFunction(name: .easeOut)
        capa.add(a, forKey: "deslizar")
    }

    /// `ultimo` es el número de orden del punto más reciente; `fin`, el que queda en el borde derecho.
    private func camino(_ valores: [Double], _ maximo: Double, _ capacidad: Int, _ ultimo: Double, _ fin: Double,
                        cerrado: Bool) -> CGPath {
        let r = bounds
        let p = CGMutablePath()
        guard valores.count > 1, r.width > 0 else { return p }
        let paso = r.width / CGFloat(max(capacidad - 1, valores.count - 1, 1))
        let n = valores.count - 1
        let puntos = valores.enumerated().map { i, v in
            CGPoint(x: r.maxX - CGFloat(fin - (ultimo - Double(n - i))) * paso,
                    y: r.maxY - r.height * CGFloat(min(max(v / max(maximo, 0.000_001), 0), 1)))
        }
        if cerrado {
            p.move(to: CGPoint(x: puntos[0].x, y: r.maxY))
            puntos.forEach { p.addLine(to: $0) }
            p.addLine(to: CGPoint(x: puntos.last!.x, y: r.maxY))
            p.closeSubpath()
        } else {
            p.addLines(between: puntos)
        }
        return p
    }
}

/// Una barra por núcleo. La dibuja Core Animation: al cambiar, cada barra sube o baja suave sin gastar CPU de Pulso.
struct Nucleos: NSViewRepresentable {
    let valores: [Double]
    func makeNSView(context: Context) -> VistaNucleos {
        let v = VistaNucleos()
        v.toolTip = "Cada barra es un núcleo del procesador"
        return v
    }
    func updateNSView(_ v: VistaNucleos, context: Context) { v.valores = valores }
    func sizeThatFits(_ p: ProposedViewSize, nsView: VistaNucleos, context: Context) -> CGSize? {
        CGSize(width: p.width ?? 200, height: 12)
    }
}

final class VistaNucleos: NSView {
    private var fondos: [CALayer] = []
    private var barras: [CALayer] = []
    var valores: [Double] = [] { didSet { colocar(animado: oldValue.count == valores.count) } }

    override init(frame: NSRect) { super.init(frame: frame); wantsLayer = true }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override func layout() { super.layout(); colocar(animado: false) }
    override func viewDidChangeEffectiveAppearance() { pintar() }

    private func pintar() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            fondos.forEach { $0.backgroundColor = NSColor.quaternaryLabelColor.cgColor }
            barras.forEach { $0.backgroundColor = NSColor.systemGreen.withAlphaComponent(0.8).cgColor }
        }
    }

    private func colocar(animado: Bool) {
        guard let capa = layer else { return }
        if barras.count != valores.count {
            (fondos + barras).forEach { $0.removeFromSuperlayer() }
            fondos = valores.map { _ in CALayer() }
            barras = valores.map { _ in CALayer() }
            for (f, b) in zip(fondos, barras) { capa.addSublayer(f); capa.addSublayer(b) }
            pintar()
        }
        let n = CGFloat(max(valores.count, 1)), hueco: CGFloat = 2
        let ancho = max((bounds.width - hueco * (n - 1)) / n, 1), alto = bounds.height
        let mover = animado && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        CATransaction.begin()
        CATransaction.setDisableActions(!mover)
        CATransaction.setAnimationDuration(0.45)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
        for (i, v) in valores.enumerated() {
            let x = CGFloat(i) * (ancho + hueco)
            let h = max(2, alto * min(max(v, 0), 1))
            CATransaction.setDisableActions(true)
            fondos[i].frame = CGRect(x: x, y: 0, width: ancho, height: alto)
            fondos[i].cornerRadius = min(ancho, alto) / 2
            barras[i].cornerRadius = min(ancho, h) / 2
            CATransaction.setDisableActions(!mover)
            barras[i].frame = CGRect(x: x, y: alto - h, width: ancho, height: h)
        }
        CATransaction.commit()
    }
}

struct Barra: View {
    let fraccion: Double
    let color: Color
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary)
                Capsule().fill(color.opacity(0.8)).frame(width: g.size.width * min(max(fraccion, 0), 1))

            }
        }
        .frame(height: 5)
        .help("Espacio usado del disco: \(porcentaje(fraccion))")
    }
}

struct Chip: View {
    let simbolo: String
    let color: Color
    let texto: String
    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: simbolo).foregroundStyle(color)
            Text(texto).foregroundStyle(.secondary)
        }
        .font(.caption)
        .padding(.horizontal, 9).padding(.vertical, 5)
        .background(.quaternary.opacity(0.5), in: Capsule())
    }
}

// MARK: - Lo que más gasta

struct Fila: View {
    let g: Grupo
    let orden: Orden
    let tope: Double
    @StateObject private var encima = Caja(false)

    var body: some View {
        let valor = orden == .cpu ? g.cpu : Double(g.memoria)
        HStack(spacing: 8) {
            Image(nsImage: g.icono)
                .resizable()
                .interpolation(.high)
                .frame(width: 20, height: 20)
                .foregroundStyle(.secondary)
            Text(g.nombre).lineLimit(1).truncationMode(.middle)
            if g.pids.count > 1 {
                Text("\(g.pids.count)").font(.caption2).foregroundStyle(.secondary)
                    .padding(.horizontal, 5).padding(.vertical, 1)
                    .background(.quaternary, in: Capsule())
                    .help("\(g.pids.count) procesos")
            }
            Spacer(minLength: 4)
            if encima.valor && !Cierre.esPulso(g) {
                // Al pasar el ratón: cerrar normal o forzar el cierre, a la vista.
                Button(g.esApp ? "Cerrar" : "Terminar") { Cierre.cerrar(g) }
                    .buttonStyle(.bordered).controlSize(.mini)
                    .help(g.esApp ? "Cerrar \(g.nombre), como con ⌘Q" : "Terminar \(g.nombre)")
                Button("Forzar") { Cierre.forzar(g) }
                    .buttonStyle(.bordered).controlSize(.mini).tint(.red)
                    .help("Forzar el cierre de \(g.nombre) (si no responde)")
            } else {
                NumeroAnimado(texto: orden == .cpu ? porcentaje(g.cpu) : bytes(g.memoria), fuente: .fila,
                              color: .secondaryLabelColor, aLaDerecha: true)
                    .frame(width: 70, alignment: .trailing)
            }
        }
        .font(.callout)
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(alignment: .leading) {
            GeometryReader { geo in
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill((orden == .cpu ? Color.green : Color.blue).opacity(0.12))
                    .frame(width: geo.size.width * min(max(valor / tope, 0), 1))

            }
        }
        .background(encima.valor ? Color.primary.opacity(0.05) : .clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        .contentShape(Rectangle())
        .onHover { encima.valor = $0 }
        .contextMenu {
            if !Cierre.esPulso(g) {
                Button(g.esApp ? "Cerrar" : "Terminar") { Cierre.cerrar(g) }
                Button("Forzar cierre…") { Cierre.forzar(g) }
                Divider()
            }
            Button("Mostrar en el Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: g.id)])
            }
        }
    }
}

// MARK: - Ajustes

struct Ajustes: View {
    @ObservedObject var m: Modelo

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text("En la barra de menús").font(.subheadline.weight(.semibold))
                Toggle("CPU", isOn: $m.barraCPU)
                Toggle("Memoria", isOn: $m.barraMemoria)
                Toggle("Red (bajada y subida)", isOn: $m.barraRed)
                Toggle("Espacio libre del disco", isOn: $m.barraDisco)
                Toggle("GPU", isOn: $m.barraGPU)
                Text("Si lo desactivas todo, verás solo el icono de Pulso.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Widget en el escritorio").font(.subheadline.weight(.semibold))
                Toggle("Mostrar widget flotante", isOn: $m.widgetActivo)
                if m.widgetActivo {
                    Picker("Tamaño", selection: $m.widgetTamano) {
                        ForEach(TamanoWidget.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    Toggle("Bloquear posición", isOn: $m.widgetFijo)
                    Text("Se queda detrás de tus ventanas y pausa el dibujo cuando queda tapado. Clic derecho sobre el widget para cambiar su tamaño.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Avisarme cuando").font(.subheadline.weight(.semibold))
                Toggle("La CPU va al máximo varios minutos", isOn: $m.avisoCPU)
                Toggle("La memoria está al límite", isOn: $m.avisoMemoria)
                Toggle("El disco está casi lleno", isOn: $m.avisoDisco)
                Toggle("La batería baja del 15 %", isOn: $m.avisoBateria)
                Text("Te dice también qué app lo está causando. Llegan como notificaciones de macOS.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Actualizar cada").font(.subheadline.weight(.semibold))
                Picker("Actualizar cada", selection: $m.intervalo) {
                    Text("1 segundo").tag(1.0)
                    Text("2 segundos").tag(2.0)
                    Text("5 segundos").tag(5.0)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                Text("Cuanto menos a menudo, menos batería gasta (aunque Pulso ya gasta muy poco).")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Toggle("Abrir Pulso al iniciar sesión", isOn: Binding(
                get: { m.alIniciarSesion },
                set: { m.cambiarInicioSesion($0) }
            ))
            HStack {
                Button("Versión \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "") · Acerca de") {
                    AcercaDe.compartido.mostrar()
                }
                .buttonStyle(.borderless)
                .font(.caption)
                .foregroundStyle(.secondary)
                Spacer()
                Button("Listo") { withAnimation(.snappy) { m.viendoAjustes = false } }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .toggleStyle(.switch)
        .controlSize(.small)
    }
}

// MARK: - Textos y colores

func colorPresion(_ p: Presion) -> Color {
    switch p {
    case .normal: .blue
    case .aviso: .yellow
    case .critica: .red
    }
}

func textoTermico(_ t: ProcessInfo.ThermalState) -> String {
    switch t {
    case .nominal: "normal"
    case .fair: "templado"
    case .serious: "caliente"
    case .critical: "muy caliente"
    @unknown default: "normal"
    }
}

func colorTermico(_ t: ProcessInfo.ThermalState) -> Color {
    switch t {
    case .nominal: .green
    case .fair: .yellow
    case .serious: .orange
    case .critical: .red
    @unknown default: .green
    }
}

func colorSalud(_ s: Double) -> Color {
    s >= 0.8 ? .green : s >= 0.7 ? .orange : .red
}

func textoSalud(_ b: Bateria) -> String {
    var t = "Salud \(Int((b.salud ?? 0) * 100)) %"
    if let c = b.ciclos { t += " · \(c) ciclos" }
    return t
}

func simboloBateria(_ b: Bateria) -> String {
    if b.cargando { return "battery.100percent.bolt" }
    switch b.porcentaje {
    case ..<13: return "battery.0percent"
    case ..<38: return "battery.25percent"
    case ..<63: return "battery.50percent"
    case ..<88: return "battery.75percent"
    default: return "battery.100percent"
    }
}

func textoBateria(_ b: Bateria) -> String {
    var t = "\(b.porcentaje) %"
    if b.cargando {
        t += " · cargando"
        if let m = b.minutos { t += ", llena en \(duracion(Double(m) * 60))" }
    } else if b.enchufado {
        t += " · enchufado"
    } else if let m = b.minutos {
        t += " · quedan \(duracion(Double(m) * 60))"
    }
    return t
}

/// Sustituto de @State (las herramientas de línea de comandos no traen la macro de SwiftUI).
final class Caja<T>: ObservableObject {
    @Published var valor: T
    init(_ v: T) { valor = v }
}
