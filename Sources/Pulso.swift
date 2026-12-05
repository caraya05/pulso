import AppKit
import SwiftUI

@main
enum Principal {
    @MainActor static let delegado = Delegado()

    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)   // sin icono en el Dock: vive en la barra de menús
        app.delegate = delegado
        app.run()
    }
}

@MainActor
final class Delegado: NSObject, NSApplicationDelegate, NSPopoverDelegate, NSWindowDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover = NSPopover()
    private var ventana: NSWindow?
    private let m = Modelo.compartido
    private lazy var widget = ControladorWidget { [weak self] in self?.abrir() }

    func applicationDidFinishLaunching(_ aviso: Notification) {
        if let b = item.button {
            b.target = self
            b.action = #selector(clic)
            b.sendAction(on: [.leftMouseUp, .rightMouseUp])
            b.imagePosition = .imageOnly
        }
        item.autosaveName = "Pulso"
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self

        m.alCambiar = { [weak self] in self?.pintarBarra() }
        m.alCambiarWidget = { [weak self] in
            DispatchQueue.main.async {
                guard let self else { return }
                self.widget.sincronizar(con: self.m)
            }
        }
        Avisos.compartido.preparar()
        m.arrancar()
        pintarBarra()
        widget.sincronizar(con: m)

        if !UserDefaults.standard.bool(forKey: "bienvenida") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { self.abrir() }
        }
    }

    /// Abrir Pulso otra vez desde el Finder o Spotlight muestra el panel.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        abrir()
        return false
    }

    @objc private func clic() {
        if NSApp.currentEvent?.type == .rightMouseUp {
            menuRapido()
        } else if popover.isShown {
            popover.performClose(nil)
        } else {
            abrir()
        }
    }

    private func menuRapido() {
        let menu = NSMenu()
        let ajustes = NSMenuItem(title: "Ajustes…", action: #selector(abrirAjustes), keyEquivalent: ",")
        ajustes.target = self
        menu.addItem(ajustes)
        let w = NSMenuItem(title: m.widgetActivo ? "Ocultar widget en escritorio" : "Mostrar widget en escritorio",
                           action: #selector(alternarWidget), keyEquivalent: "")
        w.target = self
        menu.addItem(w)
        let monitor = NSMenuItem(title: "Abrir Monitor de Actividad", action: #selector(abrirMonitor), keyEquivalent: "")
        monitor.target = self
        menu.addItem(monitor)
        let acerca = NSMenuItem(title: "Acerca de Pulso", action: #selector(abrirAcercaDe), keyEquivalent: "")
        acerca.target = self
        menu.addItem(acerca)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Salir de Pulso", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        item.menu = menu
        item.button?.performClick(nil)
        item.menu = nil
    }

    @objc private func abrirAjustes() {
        m.viendoAjustes = true
        abrir()
    }

    @objc private func alternarWidget() {
        m.widgetActivo.toggle()
    }

    @objc private func abrirMonitor() {
        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app"))
    }

    @objc private func abrirAcercaDe() {
        AcercaDe.compartido.mostrar()
    }

    func abrir() {
        guard let b = item.button else { return }
        // Si el icono no se ve (por ejemplo, tapado por la muesca de la pantalla), el panel sale en una ventana.
        guard item.isVisible, b.window?.occlusionState.contains(.visible) == true else {
            abrirVentana()
            return
        }
        if let v = ventana, v.isVisible { v.makeKeyAndOrderFront(nil); NSApp.activate(); return }
        let h = NSHostingController(rootView: Panel(m: m, cerrar: { [weak self] in self?.popover.performClose(nil) }))
        h.sizingOptions = .preferredContentSize
        popover.contentViewController = h
        m.panelAbierto = true
        popover.show(relativeTo: b.bounds, of: b, preferredEdge: .minY)
        NSApp.activate()
        popover.contentViewController?.view.window?.makeKey()
    }

    private func abrirVentana() {
        if ventana == nil {
            let h = NSHostingController(rootView: Panel(m: m, cerrar: { [weak self] in self?.ventana?.close() }))
            h.sizingOptions = .preferredContentSize
            let v = NSWindow(contentViewController: h)
            v.title = "Pulso"
            v.styleMask = [.titled, .closable, .miniaturizable]
            v.isReleasedWhenClosed = false
            v.delegate = self
            v.center()
            ventana = v
        }
        m.panelAbierto = true
        ventana?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    func windowWillClose(_ aviso: Notification) {
        if !popover.isShown { m.panelAbierto = false }
    }

    func popoverShouldDetach(_ popover: NSPopover) -> Bool { true }

    func popoverDidClose(_ aviso: Notification) {
        if ventana?.isVisible != true { m.panelAbierto = false }
        m.viendoAjustes = false
        // Sin panel no hace falta dibujar nada: se suelta la vista y no gasta.
        popover.contentViewController = nil
    }

    // MARK: Barra de menús

    private struct Trozo {
        var simbolo: String?
        var lineas: [String]
        var plantilla: String   // el texto más ancho posible, para que no baile
    }

    private var ultimaFirma = "-"
    private var simbolos: [String: NSImage] = [:]

    private func pintarBarra() {
        let l = m.lectura
        var trozos: [Trozo] = []
        if m.barraCPU { trozos.append(Trozo(simbolo: "cpu", lineas: [porcentaje(l.cpu)], plantilla: "100 %")) }
        if m.barraMemoria {
            trozos.append(Trozo(simbolo: "memorychip", lineas: [porcentaje(l.memFraccion)], plantilla: "100 %"))
        }
        if m.barraRed {
            trozos.append(Trozo(simbolo: nil, lineas: ["↑ " + velocidad(l.subida), "↓ " + velocidad(l.bajada)],
                                plantilla: "↓ 999,9 MB/s"))
        }
        if m.barraGPU, let g = l.gpu {
            trozos.append(Trozo(simbolo: "cube.transparent", lineas: [porcentaje(g)], plantilla: "100 %"))
        }
        if m.barraDisco {
            trozos.append(Trozo(simbolo: "internaldrive", lineas: [espacio(l.discoLibre)], plantilla: "999,9 GB"))
        }
        let b = item.button
        let firma = trozos.map { $0.lineas.joined(separator: "|") }.joined(separator: "·")
        guard firma != ultimaFirma || b?.image == nil else { return }
        ultimaFirma = firma
        if trozos.isEmpty {
            let i = NSImage(systemSymbolName: "waveform.path.ecg", accessibilityDescription: "Pulso")
            i?.isTemplate = true
            b?.image = i
        } else {
            b?.image = dibujar(trozos)
        }
        var resumen = "CPU \(porcentaje(l.cpu)), memoria \(porcentaje(l.memFraccion))"
        if m.barraRed { resumen += ", bajada \(velocidad(l.bajada)), subida \(velocidad(l.subida))" }
        b?.toolTip = "Pulso · " + resumen
        b?.setAccessibilityLabel("Pulso: " + resumen)
    }

    private func dibujar(_ trozos: [Trozo]) -> NSImage {
        let grande = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        let pequena = NSFont.monospacedDigitSystemFont(ofSize: 9, weight: .semibold)
        let config = NSImage.SymbolConfiguration(pointSize: 12, weight: .medium)
        let alto: CGFloat = 18, hueco: CGFloat = 4, separacion: CGFloat = 9

        struct Pieza { var x: CGFloat; var simbolo: NSImage?; var lineas: [String]; var fuente: NSFont; var ancho: CGFloat }
        var piezas: [Pieza] = []
        var x: CGFloat = 0
        for t in trozos {
            let fuente = t.lineas.count > 1 ? pequena : grande
            let s = t.simbolo.flatMap { nombre in
                if let c = simbolos[nombre] { return c }
                let i = NSImage(systemSymbolName: nombre, accessibilityDescription: nil)?.withSymbolConfiguration(config)
                simbolos[nombre] = i
                return i
            }
            let anchoTexto = ceil((t.plantilla as NSString).size(withAttributes: [.font: fuente]).width)
            piezas.append(Pieza(x: x, simbolo: s, lineas: t.lineas, fuente: fuente, ancho: anchoTexto))
            x += (s.map { $0.size.width + hueco } ?? 0) + anchoTexto + separacion
        }
        let ancho = max(x - separacion, 1)

        let imagen = NSImage(size: NSSize(width: ancho, height: alto), flipped: false) { _ in
            for p in piezas {
                var px = p.x
                if let s = p.simbolo {
                    s.draw(in: NSRect(x: px, y: (alto - s.size.height) / 2, width: s.size.width, height: s.size.height))
                    px += s.size.width + hueco
                }
                let atributos: [NSAttributedString.Key: Any] = [.font: p.fuente, .foregroundColor: NSColor.black]
                if p.lineas.count == 1 {
                    let t = p.lineas[0] as NSString
                    let tam = t.size(withAttributes: atributos)
                    t.draw(at: NSPoint(x: px + p.ancho - tam.width, y: (alto - tam.height) / 2), withAttributes: atributos)
                } else {
                    for (i, linea) in p.lineas.enumerated() {
                        let t = linea as NSString
                        let tam = t.size(withAttributes: atributos)
                        t.draw(at: NSPoint(x: px + p.ancho - tam.width, y: i == 0 ? alto / 2 - 1 : -1), withAttributes: atributos)
                    }
                }
            }
            return true
        }
        // Se dibuja una sola vez en un mapa de bits: así la barra solo tiene que copiarlo.
        let escala = item.button?.window?.backingScaleFactor ?? 2
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(ceil(ancho * escala)),
                                         pixelsHigh: Int(alto * escala), bitsPerSample: 8, samplesPerPixel: 4,
                                         hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                         bytesPerRow: 0, bitsPerPixel: 0) else { return imagen }
        rep.size = NSSize(width: ceil(ancho), height: alto)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        imagen.draw(in: NSRect(origin: .zero, size: rep.size))
        NSGraphicsContext.restoreGraphicsState()
        let final = NSImage(size: rep.size)
        final.addRepresentation(rep)
        final.isTemplate = true   // macOS la pinta en blanco o negro según la barra
        return final
    }
}
