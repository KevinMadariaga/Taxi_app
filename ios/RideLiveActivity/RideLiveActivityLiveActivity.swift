//
//  RideLiveActivityLiveActivity.swift
//  RideLiveActivity
//
//  Llegada del conductor, y luego el avance hasta el destino, en la pantalla de bloqueo y la Dynamic Island del
//  cliente (diseño A). La crea y actualiza `LiveArrivalService` (Dart) y, con
//  la app dormida, la función `onLlegadaEnVivo` por push.
//

import ActivityKit
import SwiftUI
import WidgetKit

/// El de `LiveArrivalService.appGroupId` y `functions/llegada_en_vivo.js`.
private let appGroupId = "group.com.taxiya.app.liveactivity"
private let sharedDefault = UserDefaults(suiteName: appGroupId)!

private let rideAmber = Color(red: 1, green: 0.678, blue: 0.231)
private let cardBackground = Color(red: 0.11, green: 0.12, blue: 0.14)
private let secondaryText = Color(red: 0.79, green: 0.81, blue: 0.84)
private let barTrack = Color(red: 0.29, green: 0.32, blue: 0.36)
/// Ámbar más oscuro para la flecha: sobre blanco el de marca no se lee.
private let arrowAmber = Color(red: 0.878, green: 0.541, blue: 0.063)

/// Se llama así por el paquete `live_activities`: tiene que coincidir.
struct LiveActivitiesAppAttributes: ActivityAttributes, Identifiable {
    public typealias LiveDeliveryData = ContentState

    /// Desde la app llega solo `appGroupId` (los datos van en el App Group).
    /// Desde el servidor llegan también title, body y progress.
    public struct ContentState: Codable, Hashable {
        var appGroupId: String?
        var title: String?
        var body: String?
        var progress: Double?
    }

    var id = UUID()
}

extension LiveActivitiesAppAttributes {
    func prefixedKey(_ key: String) -> String {
        return "\(id)_\(key)"
    }
}

/// Lo que se muestra: lo del push si lo hay, si no lo que guardó la app.
private struct Arrival {
    let title: String
    let body: String
    let progress: Double

    init(_ context: ActivityViewContext<LiveActivitiesAppAttributes>) {
        let attributes = context.attributes
        let shared = SharedArrival(attributes)
        // Con la app abierta mandan sus datos (por la ruta); el servidor mide en
        // línea recta y solo se usa cuando la app lleva rato sin actualizar.
        let appIsFresh = Date().timeIntervalSince1970 - shared.updatedAt < 25
        let state = context.state
        let pushed = SharedArrival(title: state.title, body: state.body, progress: state.progress)
        let (first, second) = appIsFresh || state.title == nil ? (shared, pushed) : (pushed, shared)
        title = first.title ?? second.title ?? "Tu conductor va en camino"
        body = first.body ?? second.body ?? ""
        progress = min(1, max(0, first.progress ?? second.progress ?? 0))
    }

    var arrived: Bool { progress >= 1 }

    /// "Llega en 4 min · 1.20 km" → "4 min", para la Dynamic Island.
    var shortEta: String {
        if arrived { return "Llegó" }
        let first = title.components(separatedBy: " · ").first ?? title
        return first
            .replacingOccurrences(of: "Llegas en ", with: "")
            .replacingOccurrences(of: "Llega en ", with: "")
    }
}

/// Lo último que escribió la app en el App Group.
private struct SharedArrival {
    let title: String?
    let body: String?
    let progress: Double?
    let updatedAt: Double

    init(title: String?, body: String?, progress: Double?, updatedAt: Double = 0) {
        self.title = title
        self.body = body
        self.progress = progress
        self.updatedAt = updatedAt
    }

    init(_ attributes: LiveActivitiesAppAttributes) {
        title = sharedDefault.string(forKey: attributes.prefixedKey("title"))
        body = sharedDefault.string(forKey: attributes.prefixedKey("body"))
        progress = sharedDefault.object(forKey: attributes.prefixedKey("progress")) as? Double
        updatedAt = sharedDefault.double(forKey: attributes.prefixedKey("updatedAt"))
    }
}

private struct RideIcon: View {
    let size: CGFloat

    var body: some View {
        Image("RideIcon")
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.26))
    }
}

/// Punta de flecha de navegación, apuntando a la derecha.
private struct NavigationArrow: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + rect.width * 0.17, y: rect.minY + rect.height * 0.12))
        path.addLine(to: CGPoint(x: rect.maxX - rect.width * 0.12, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.17, y: rect.maxY - rect.height * 0.12))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.33, y: rect.midY))
        path.closeSubpath()
        return path
    }
}

/// Flecha ámbar en círculo blanco con borde ámbar (diseño B).
private struct ArrowMarker: View {
    let size: CGFloat

    var body: some View {
        ZStack {
            Circle().fill(Color.white)
            Circle().stroke(rideAmber, lineWidth: 3)
            NavigationArrow()
                .fill(arrowAmber)
                .frame(width: size * 0.5, height: size * 0.5)
        }
        .frame(width: size, height: size)
    }
}

/// Barra ámbar con la flecha avanzando hacia la recogida o el destino.
private struct ArrivalBar: View {
    let progress: Double

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let marker: CGFloat = 28
            ZStack(alignment: .leading) {
                Capsule().fill(barTrack).frame(height: 6)
                Capsule()
                    .fill(rideAmber)
                    .frame(width: max(6, width * progress), height: 6)
                Circle()
                    .fill(Color.white)
                    .overlay(Circle().stroke(Color.black, lineWidth: 3))
                    .frame(width: 14, height: 14)
                    .offset(x: width - 14)
                ArrowMarker(size: marker)
                    .offset(x: min(max(0, width * progress - marker / 2), width - marker - 14))
            }
            .frame(height: geo.size.height)
        }
        .frame(height: 30)
        .accessibilityLabel(Text("Avance del viaje"))
        .accessibilityValue(Text("\(Int(progress * 100)) por ciento"))
    }
}

private struct ArrivalLockScreen: View {
    let arrival: Arrival

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(arrival.title)
                        .font(.system(size: 19, weight: .heavy))
                        .foregroundStyle(Color.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Text(arrival.body)
                        .font(.system(size: 14))
                        .foregroundStyle(secondaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
                RideIcon(size: 32)
            }
            ArrivalBar(progress: arrival.progress)
        }
        .padding(16)
    }
}

struct RideLiveActivityLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LiveActivitiesAppAttributes.self) { context in
            ArrivalLockScreen(arrival: Arrival(context))
                .activityBackgroundTint(cardBackground)
                .activitySystemActionForegroundColor(Color.white)
        } dynamicIsland: { context in
            let arrival = Arrival(context)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    RideIcon(size: 28)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(arrival.shortEta)
                        .font(.system(size: 20, weight: .heavy))
                        .foregroundStyle(rideAmber)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(arrival.body)
                            .font(.system(size: 14))
                            .foregroundStyle(secondaryText)
                            .lineLimit(1)
                        ArrivalBar(progress: arrival.progress)
                    }
                }
            } compactLeading: {
                RideIcon(size: 20)
            } compactTrailing: {
                Text(arrival.shortEta)
                    .font(.system(size: 14, weight: .heavy))
                    .foregroundStyle(rideAmber)
            } minimal: {
                RideIcon(size: 20)
            }
        }
    }
}
