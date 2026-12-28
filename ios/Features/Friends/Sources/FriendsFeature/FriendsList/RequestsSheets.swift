import SwiftUI
import HydraDesign
import HydraModel
import HydraUI

/// Requests and Add friend, side by side under the search field.
struct RequestsBar: View {
    let pending: Int
    let onRequestsClick: () -> Void
    let onAddFriendClick: () -> Void
    /// Android's 52 dp, grown with Dynamic Type.
    @ScaledMetric(relativeTo: .subheadline) private var height: CGFloat = 52
    private static let stackedRowHeight: CGFloat = 52

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: HydraRadius.medium, style: .continuous)
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) {
                requestsButton(stacked: false)
                HydraVerticalDivider().frame(height: 24)
                addFriendButton(stacked: false)
            }
            .frame(height: height)
            VStack(spacing: 0) {
                requestsButton(stacked: true)
                HydraDivider()
                addFriendButton(stacked: true)
            }
        }
        .background(HydraColors.surfaceLow, in: shape)
        .overlay(shape.strokeBorder(HydraColors.border, lineWidth: 1))
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
    }

    private func requestsButton(stacked: Bool) -> some View {
        let requests = String(localized: "Requests", bundle: #bundle)
        return Button(action: onRequestsClick) {
            HStack(spacing: 10) {
                HydraIconImage(.userPlus, size: 20)
                    .foregroundStyle(HydraColors.body)
                Text(requests)
                    .font(HydraFont.titleSmall)
                    .foregroundStyle(HydraColors.muted)
                if pending > 0 {
                    CountBadge(min(pending, CountBadge.max), fill: HydraColors.muted, ink: HydraColors.background)
                }
                Spacer(minLength: 0)
            }
            .padding(.leading, 14)
            .padding(.trailing, 8)
            .padding(.vertical, stacked ? 8 : 0)
            .frame(maxWidth: stacked ? .infinity : nil, minHeight: stacked ? Self.stackedRowHeight : nil, maxHeight: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(pending > 0 ? "\(requests), \(pending)" : requests)
    }

    private func addFriendButton(stacked: Bool) -> some View {
        Button(action: onAddFriendClick) {
            HStack(spacing: 6) {
                HydraIconImage(.plus, size: 16)
                    .foregroundStyle(HydraColors.body)
                Text("Add friend", bundle: #bundle)
                    .font(HydraFont.titleSmall)
                    .foregroundStyle(HydraColors.body)
            }
            .padding(.leading, 14)
            .padding(.trailing, 18)
            .padding(.vertical, stacked ? 8 : 0)
            .frame(maxWidth: stacked ? .infinity : nil, minHeight: stacked ? Self.stackedRowHeight : nil, maxHeight: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

/// Pending requests, received first. Port of Android's `RequestsSheet`.
struct RequestsSheet: View {
    let state: FriendsSuccess
    let onProfileClick: (UserSummary) -> Void
    let onAccept: (String) -> Void
    let onRefuse: (String) -> Void
    let onCancel: (String) -> Void

    var body: some View {
        LazyVStack(spacing: 0) {
            ForEach(state.received, id: \.id) { request in
                ReceivedRequestRow(
                    request: request,
                    onProfileClick: { onProfileClick(request.user) },
                    onAccept: { onAccept(request.id) },
                    onRefuse: { onRefuse(request.id) }
                )
            }
            ForEach(state.sent, id: \.id) { request in
                SentRequestRow(
                    request: request,
                    onProfileClick: { onProfileClick(request.user) },
                    onCancel: { onCancel(request.id) }
                )
            }
        }
        .padding(.bottom, 16)
        .fittedSheet(maxContentHeight: 480) {
            Text("Requests", bundle: #bundle)
                .font(HydraFont.sheetTitle)
                .foregroundStyle(HydraColors.muted)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, 24)
                .padding(.bottom, 8)
            if !state.hasRequests {
                Text("No pending requests", bundle: #bundle)
                    .font(HydraFont.body)
                    .foregroundStyle(HydraColors.secondary)
                    .padding(.horizontal, 24)
                    .padding(.top, 8)
                    .padding(.bottom, 32)
            }
        }
    }
}
