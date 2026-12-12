import Core
import SwiftUI

/// The switch for music art from Deezer, in the Lidarr server editor. It covers every Lidarr server.
struct DeezerArtSection: View {
    @AppStorage(ExternalArtResolver.enabledKey) private var isOn = true

    var body: some View {
        Section {
            Toggle("Missing Art from Deezer", isOn: $isOn)
                .onChange(of: isOn) { _, on in
                    // Turning it back on looks everything up again.
                    if on { Task { await ExternalArtResolver.shared.clearCache() } }
                }
        } header: {
            Text("Images")
        } footer: {
            Text("When Lidarr has no picture for an artist or album, look it up on Deezer, then for artists on Apple Music, by its MusicBrainz ID. Only that ID is sent to MusicBrainz, and only the Deezer or Apple Music ID to those services. Applies to every Lidarr server.")
        }
    }
}
