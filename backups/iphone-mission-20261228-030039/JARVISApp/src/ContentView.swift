import SwiftUI

struct ContentView: View {
    @State private var messages = [Message]()
    @State private var inputText = ""
    @State private var isLoading = false
    @State private var modelLoaded = false
    
    var body: some View {
        NavigationView {
            VStack {
                // Model loader
                ModelLoader()
                    .padding()
                
                ScrollView {
                    LazyVStack {
                        ForEach(messages) { message in
                            MessageView(message: message)
                                .padding(.horizontal)
                        }
                    }
                }
                .frame(maxHeight: 300)
                
                Divider()
                
                HStack {
                    TextField("Type a message", text: $inputText)
                        .textFieldStyle(RoundedBorderTextFieldStyle())
                    
                    Button(action: sendMessage) {
                        Text("Send")
                            .padding(.horizontal)
                            .padding(.vertical, 8)
                            .background(Color.blue)
                            .foregroundColor(.white)
                            .cornerRadius(8)
                    }
                    .disabled(isLoading || inputText.isEmpty || !modelLoaded)
                    
                    if isLoading {
                        ProgressView()
                            .padding(.horizontal)
                    }
                }
                .padding()
            }
            .navigationTitle("JARVIS")
        }
    }
    
    func sendMessage() {
        guard !inputText.isEmpty else { return }
        
        let userMessage = Message(text: inputText, isUser: true)
        messages.append(userMessage)
        inputText = ""
        isLoading = true
        
        // Simulate AI response
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            let aiMessage = Message(text: "Hello! This is a simulated AI response using the MiniCPM5 model.", isUser: false)
            messages.append(aiMessage)
            isLoading = false
        }
    }
}

struct Message: Identifiable {
    let id = UUID()
    let text: String
    let isUser: Bool
}

struct MessageView: View {
    let message: Message
    
    var body: some View {
        HStack {
            if message.isUser {
                Spacer()
            }
            
            Text(message.text)
                .padding(.vertical, 4)
            
            if !message.isUser {
                Spacer()
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(message.isUser ? Color.blue.opacity(0.3) : Color.gray.opacity(0.1))
        )
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
    }
}
