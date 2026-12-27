import SwiftUI

struct ModelLoader: View {
    @State private var isLoading = false
    @State private var modelLoaded = false
    
    var body: some View {
        VStack {
            if isLoading {
                ProgressView("Loading model...")
            } else if modelLoaded {
                Text("Model loaded successfully!")
                    .foregroundColor(.green)
            } else {
                Button("Load Model") {
                    loadModel()
                }
            }
        }
        .padding()
    }
    
    func loadModel() {
        isLoading = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            modelLoaded = true
            isLoading = false
        }
    }
}

struct ModelLoader_Previews: PreviewProvider {
    static var previews: some View {
        ModelLoader()
    }
}
