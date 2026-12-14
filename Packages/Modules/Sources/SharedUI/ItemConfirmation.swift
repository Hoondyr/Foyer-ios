import SwiftUI

extension View {
    /// A question about one item of a list, attached to that item's row or card.
    ///
    /// On iOS 26 a confirmation opens as a popover pointing at the view it is attached to. Attached
    /// to the whole screen it points at the top; attached to the row, it opens from what was
    /// long-pressed. Only the row whose item is `pending` presents it.
    public func itemConfirmation<Item: Identifiable, Actions: View>(
        _ title: String,
        for item: Item,
        pending: Binding<Item?>,
        @ViewBuilder actions: @escaping (Item) -> Actions
    ) -> some View {
        confirmationDialog(
            title,
            isPresented: Binding(
                get: { pending.wrappedValue?.id == item.id },
                set: { if !$0, pending.wrappedValue?.id == item.id { pending.wrappedValue = nil } }
            ),
            titleVisibility: .visible,
            presenting: pending.wrappedValue,
            actions: actions
        )
    }

    /// `itemConfirmation` with a message under the title.
    public func itemConfirmation<Item: Identifiable, Actions: View, Message: View>(
        _ title: String,
        for item: Item,
        pending: Binding<Item?>,
        @ViewBuilder actions: @escaping (Item) -> Actions,
        @ViewBuilder message: @escaping (Item) -> Message
    ) -> some View {
        confirmationDialog(
            title,
            isPresented: Binding(
                get: { pending.wrappedValue?.id == item.id },
                set: { if !$0, pending.wrappedValue?.id == item.id { pending.wrappedValue = nil } }
            ),
            titleVisibility: .visible,
            presenting: pending.wrappedValue,
            actions: actions,
            message: message
        )
    }
}
