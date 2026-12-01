import AppKit
import SwiftUI

extension View {
    /// Makes the window's search field give up keyboard focus on Escape while it is empty (the
    /// first Escape still clears its text, as usual) and on any click outside it, which then
    /// goes on to do its normal job.
    ///
    /// Done with an AppKit event monitor: `searchFocused(_:)` needs macOS 15, and keys typed
    /// into the toolbar field go to its field editor, which SwiftUI key handlers never see.
    func resignsSearchFocusOnEscapeOrOutsideClick() -> some View {
        modifier(SearchFocusResigner())
    }
}

private struct SearchFocusResigner: ViewModifier {
    @State private var monitor: Any?

    func body(content: Content) -> some View {
        content
            .onAppear {
                guard monitor == nil else { return }
                monitor = NSEvent.addLocalMonitorForEvents(
                    matching: [.keyDown, .leftMouseDown, .rightMouseDown],
                    handler: Self.handle
                )
            }
            .onDisappear {
                if let monitor { NSEvent.removeMonitor(monitor) }
                monitor = nil
            }
    }

    private static let escapeKeyCode: UInt16 = 53

    /// Returns `nil` to swallow the event, which only an Escape that ends editing does.
    private static func handle(_ event: NSEvent) -> NSEvent? {
        guard let window = event.window, let field = window.focusedSearchField else { return event }
        switch event.type {
        case .keyDown where event.keyCode == escapeKeyCode && field.stringValue.isEmpty:
            window.makeFirstResponder(nil)
            return nil
        case .leftMouseDown, .rightMouseDown:
            if !field.bounds.contains(field.convert(event.locationInWindow, from: nil)) {
                window.makeFirstResponder(nil)
            }
            return event
        default:
            return event
        }
    }
}

private extension NSWindow {
    /// The search field being edited, if any: while editing, the first responder is the
    /// window's field editor, whose delegate is the field.
    var focusedSearchField: NSSearchField? {
        guard let editor = firstResponder as? NSTextView, editor.isFieldEditor else { return nil }
        return editor.delegate as? NSSearchField
    }
}
