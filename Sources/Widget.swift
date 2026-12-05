import AppKit
import SwiftUI

/// Panel flotante fijado al nivel del escritorio: no roba el foco y se queda detrás de las apps normales.
final class PanelEscritorio: NSPanel {
    var bloqueado = false
    private var eventoClic: NSEvent?

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            eventoClic = event
            super.sendEvent(event)
        case .leftMouseDragged:
            if !bloqueado, let inicio = eventoClic {
                eventoClic = nil
                performDrag(with: inicio)
                return
            }
            super.sendEvent(event)
        case .leftMouseUp:
            eventoClic = nil
            super.sendEvent(event)
        default:
            super.sendEvent(event)
        }
    }
}

/// Gestiona la ventana del widget flotante de Pulso: posición, tamaño, visibilidad y ahorro de energía.
@MainActor
final class ControladorWidget: NSObject, NSWindowDelegate {
    private var panel: PanelEscritorio?
    private var observadores: [NSObjectProtocol] = []
    private var pantallaApagada = false
    private let abrirPanelPrincipal: () -> Void

    init(abrirPanelPrincipal: @escaping () -> Void) {
        self.abrirPanelPrincipal = abrirPanelPrincipal
        super.init()
        let ws = NSWorkspace.shared.notificationCenter
        observadores.append(ws.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.pantallaApagada = true
                self?.actualizarVisibilidad()
            }
        })
        observadores.append(ws.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.pantallaApagada = false
                self?.actualizarVisibilidad()
            }
        })
        observadores.append(NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.asegurarEnPantalla()
            }
        })
    }

    func sincronizar(con m: Modelo) {
        if m.widgetActivo {
            mostrar(m)
        } else {
            ocultar()
        }
    }

    private func mostrar(_ m: Modelo) {
        if let p = panel {
            p.bloqueado = m.widgetFijo
            p.isMovable = !m.widgetFijo
            p.isMovableByWindowBackground = !m.widgetFijo
            ajustarTamano(p, tamano: m.widgetTamano)
            p.orderFront(nil)
            actualizarVisibilidad()
            return
        }

        let tam = dimensiones(para: m.widgetTamano)
        let marco = marcoInicial(tamano: tam)
        let p = PanelEscritorio(
            contentRect: marco,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        p.collectionBehavior = [.canJoinAllSpaces, .ignoresCycle]
        p.bloqueado = m.widgetFijo
        p.isMovable = !m.widgetFijo
        p.isMovableByWindowBackground = !m.widgetFijo
        p.isReleasedWhenClosed = false
        p.hidesOnDeactivate = false
        p.delegate = self

        let hosting = NSHostingController(rootView: VistaWidget(m: m, abrirPulso: abrirPanelPrincipal))
        hosting.view.wantsLayer = true
        hosting.view.layer?.backgroundColor = NSColor.clear.cgColor
        p.contentViewController = hosting
        p.setFrame(marco, display: true)
        p.orderFront(nil)

        observadores.append(NotificationCenter.default.addObserver(
            forName: NSWindow.didChangeOcclusionStateNotification,
            object: p,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.actualizarVisibilidad() }
        })

        panel = p
        asegurarEnPantalla()
        actualizarVisibilidad()
    }

    private func ocultar() {
        panel?.orderOut(nil)
        panel?.contentViewController = nil
        panel = nil
        Modelo.compartido.widgetVisible = false
    }

    private func dimensiones(para tamano: TamanoWidget) -> NSSize {
        switch tamano {
        case .compacto: NSSize(width: 224, height: 112)
        case .mediano: NSSize(width: 312, height: 156)
        case .completo: NSSize(width: 312, height: 256)
        }
    }

    private func ajustarTamano(_ p: NSPanel, tamano: TamanoWidget) {
        let nuevo = dimensiones(para: tamano)
        guard p.frame.size != nuevo else { return }
        // Mantener anclada la esquina superior izquierda al cambiar de tamaño.
        let esquinaSupY = p.frame.maxY
        let origen = NSPoint(x: p.frame.minX, y: esquinaSupY - nuevo.height)
        p.setFrame(NSRect(origin: origen, size: nuevo), display: true, animate: true)
        asegurarEnPantalla()
        guardarPosicion(p.frame.origin)
    }

    private func marcoInicial(tamano: NSSize) -> NSRect {
        let d = UserDefaults.standard
        if d.object(forKey: "widgetX") != nil && d.object(forKey: "widgetY") != nil {
            let x = d.double(forKey: "widgetX")
            let y = d.double(forKey: "widgetY")
            return NSRect(origin: NSPoint(x: x, y: y), size: tamano)
        }
        let pantalla = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        let x = pantalla.maxX - tamano.width - 20
        let y = pantalla.maxY - tamano.height - 20
        return NSRect(origin: NSPoint(x: x, y: y), size: tamano)
    }

    private func guardarPosicion(_ punto: NSPoint) {
        let d = UserDefaults.standard
        d.set(Double(punto.x), forKey: "widgetX")
        d.set(Double(punto.y), forKey: "widgetY")
    }

    private func asegurarEnPantalla() {
        guard let p = panel else { return }
        let pantallas = NSScreen.screens
        guard !pantallas.isEmpty else { return }
        let destino = pantallas.first(where: { $0.visibleFrame.intersects(p.frame) }) ?? NSScreen.main ?? pantallas[0]
        let area = destino.visibleFrame
        var f = p.frame
        let margen: CGFloat = 12
        f.origin.x = min(max(f.origin.x, area.minX + margen), max(area.minX + margen, area.maxX - f.width - margen))
        f.origin.y = min(max(f.origin.y, area.minY + margen), max(area.minY + margen, area.maxY - f.height - margen))
        if f.origin != p.frame.origin {
            p.setFrameOrigin(f.origin)
            guardarPosicion(f.origin)
        }
    }

    private func actualizarVisibilidad() {
        guard let p = panel, Modelo.compartido.widgetActivo, !pantallaApagada else {
            Modelo.compartido.widgetVisible = false
            return
        }
        Modelo.compartido.widgetVisible = p.isVisible && p.occlusionState.contains(.visible)
    }

    func windowDidMove(_ notification: Notification) {
        guard let p = panel else { return }
        guardarPosicion(p.frame.origin)
    }
}

// MARK: - Vista del widget flotante

struct VistaWidget: View {
    @ObservedObject var m: Modelo
    var abrirPulso: () -> Void

    var body: some View {
        let l = m.lectura
        VStack(alignment: .leading, spacing: 10) {
            cabecera(l)
            switch m.widgetTamano {
            case .compacto:
                vistaCompacta(l)
            case .mediano:
                vistaMediana(l)
            case .completo:
                vistaMediana(l)
                Divider().opacity(0.5)
                vistaProcesos
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
        )
        .monospacedDigit()
        .contextMenu {
            Menu("Tamaño") {
                ForEach(TamanoWidget.allCases) { tam in
                    Button {
                        m.widgetTamano = tam
                    } label: {
                        if m.widgetTamano == tam {
                            Label(tam.rawValue, systemImage: "checkmark")
                        } else {
                            Text(tam.rawValue)
                        }
                    }
                }
            }
            Toggle("Bloquear posición", isOn: $m.widgetFijo)
            Divider()
            Button("Abrir Pulso") { abrirPulso() }
            Button("Ocultar widget") { m.widgetActivo = false }
        }
    }

    private func cabecera(_ l: Lectura) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "waveform.path.ecg")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.green)
            Text("Pulso")
                .font(.caption.weight(.semibold))
            Spacer()
            if let b = l.bateria {
                HStack(spacing: 3) {
                    Image(systemName: simboloBateria(b))
                        .foregroundStyle(b.porcentaje <= 20 && !b.enchufado ? .red : .green)
                    Text("\(b.porcentaje) %")
                        .foregroundStyle(.secondary)
                }
                .font(.caption2.weight(.medium))
            }
            if m.widgetFijo {
                Image(systemName: "lock.fill")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    private func vistaCompacta(_ l: Lectura) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            filaMetrica(simbolo: "cpu", titulo: "CPU", valor: porcentaje(l.cpu), fraccion: l.cpu, color: .green)
            filaMetrica(simbolo: "memorychip", titulo: "RAM", valor: porcentaje(l.memFraccion), fraccion: l.memFraccion, color: colorPresion(l.presion))
        }
    }

    private func vistaMediana(_ l: Lectura) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                filaMetrica(simbolo: "cpu", titulo: "CPU", valor: porcentaje(l.cpu), fraccion: l.cpu, color: .green)
                filaMetrica(simbolo: "memorychip", titulo: "RAM", valor: porcentaje(l.memFraccion), fraccion: l.memFraccion, color: colorPresion(l.presion))
            }
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Label("Red", systemImage: "network")
                        .font(.caption2).foregroundStyle(.secondary)
                    HStack(spacing: 6) {
                        Text("↓ \(velocidad(l.bajada))").foregroundStyle(.blue)
                        Text("↑ \(velocidad(l.subida))").foregroundStyle(.orange)
                    }
                    .font(.caption2.weight(.medium))
                    .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Label("Disco", systemImage: "internaldrive")
                            .font(.caption2).foregroundStyle(.secondary)
                        Spacer()
                        Text(espacio(l.discoLibre))
                            .font(.caption2.weight(.semibold))
                    }
                    Barra(fraccion: l.discoFraccionUsada, color: .purple)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: 10) {
                if let g = l.gpu {
                    Label("GPU \(porcentaje(g))", systemImage: "cube.transparent")
                        .font(.caption2)
                        .foregroundStyle(g > 0.85 ? .orange : .secondary)
                }
                Label(textoTermico(l.termico), systemImage: "thermometer.medium")
                    .font(.caption2)
                    .foregroundStyle(colorTermico(l.termico))
                Spacer()
                Text("\(bytes(l.memUsada)) / \(bytes(l.memTotal))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var vistaProcesos: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Lo que más gasta").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                Spacer()
                Text(m.orden.rawValue).font(.caption2).foregroundStyle(.tertiary)
            }
            let top = Array(m.masGastan.prefix(3))
            if top.isEmpty {
                Text("Midiendo…").font(.caption2).foregroundStyle(.secondary)
            } else {
                ForEach(top) { g in
                    HStack(spacing: 6) {
                        Image(nsImage: g.icono)
                            .resizable()
                            .frame(width: 14, height: 14)
                        Text(g.nombre)
                            .font(.caption2)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer()
                        Text(m.orden == .cpu ? porcentaje(g.cpu) : bytes(g.memoria))
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private func filaMetrica(simbolo: String, titulo: String, valor: String, fraccion: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Label(titulo, systemImage: simbolo)
                    .font(.caption2).foregroundStyle(.secondary)
                Spacer()
                Text(valor)
                    .font(.caption.weight(.semibold))
            }
            Barra(fraccion: fraccion, color: color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
