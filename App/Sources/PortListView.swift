import AppKit
import MacTermXCore
import SwiftUI

struct PortListView: View {
    @ObservedObject var viewModel: PortListViewModel
    @Binding var selection: SerialDevice?
    /// Double-click: open the port's session tab and connect.
    var onConnect: (SerialDevice) -> Void
    /// Context menu: open the session tab without connecting.
    var onOpen: (SerialDevice) -> Void

    var body: some View {
        List(viewModel.ports, selection: $selection) { device in
            VStack(alignment: .leading, spacing: 2) {
                Text(device.name)
                    .font(.body)
                Text(device.path)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let vendorId = device.vendorId, let productId = device.productId {
                    Text("VID \(vendorId) · PID \(productId)")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
            .tag(device)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(accessibilityLabel(for: device)))
        }
        .contextMenu(forSelectionType: SerialDevice.self) { devices in
            if let device = devices.first {
                Button("Connect") { onConnect(device) }
                Button("Open Session Without Connecting") { onOpen(device) }
                Divider()
                Button("Copy Device Path") { copyToPasteboard(device.path) }
                if let vendorId = device.vendorId, let productId = device.productId {
                    Button("Copy VID/PID") { copyToPasteboard("\(vendorId):\(productId)") }
                }
            }
        } primaryAction: { devices in
            // Double-click on a row.
            if let device = devices.first { onConnect(device) }
        }
        .overlay {
            if viewModel.ports.isEmpty {
                EmptyStateView(
                    title: "No Serial Ports",
                    systemImage: "cable.connector.slash",
                    message: "Connect a USB-to-serial adapter to see it here."
                )
            }
        }
        .toolbar {
            ToolbarItem {
                Button("Refresh", systemImage: "arrow.clockwise") {
                    Task { await viewModel.refresh() }
                }
            }
        }
    }

    private func copyToPasteboard(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    private func accessibilityLabel(for device: SerialDevice) -> String {
        var label = "\(device.name), \(device.path)"
        if let vendorId = device.vendorId, let productId = device.productId {
            label += ", vendor \(vendorId), product \(productId)"
        }
        return label
    }
}
