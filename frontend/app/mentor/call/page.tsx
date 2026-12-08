"use client";
import React, { useState, useEffect, useRef } from 'react';
import { Mic, MicOff, Video, VideoOff, PhoneOff, Settings, Users, MessageCircle, Maximize2, Share2, Monitor, MonitorOff } from 'lucide-react';
import { toast } from "@/src/lib/toast";
interface PeerConnection {
    connection: RTCPeerConnection;
    stream: MediaStream;
}
export default function VideoCallPage() {
    const [isMicOn, setIsMicOn] = useState(true);
    const [isCamOn, setIsCamOn] = useState(true);
    const [isScreenSharing, setIsScreenSharing] = useState(false);
    const [isConnected, setIsConnected] = useState(false);
    const [callDuration, setCallDuration] = useState(0);
    const [showChat, setShowChat] = useState(false);
    const [chatMessages, setChatMessages] = useState<{
        sender: string;
        message: string;
    }[]>([]);
    const [newMessage, setNewMessage] = useState('');
    const localVideoRef = useRef<HTMLVideoElement>(null);
    const remoteVideoRef = useRef<HTMLVideoElement>(null);
    const localStreamRef = useRef<MediaStream | null>(null);
    const peerConnectionRef = useRef<RTCPeerConnection | null>(null);
    useEffect(() => {
        initLocalVideo();
        return () => {
            cleanupResources();
        };
    }, []);
    useEffect(() => {
        let interval: NodeJS.Timeout;
        if (isConnected) {
            interval = setInterval(() => {
                setCallDuration(prev => prev + 1);
            }, 1000);
        }
        return () => clearInterval(interval);
    }, [isConnected]);
    const initLocalVideo = async () => {
        try {
            const stream = await navigator.mediaDevices.getUserMedia({
                video: true,
                audio: true
            });
            localStreamRef.current = stream;
            if (localVideoRef.current) {
                localVideoRef.current.srcObject = stream;
            }
            setIsConnected(true);
        }
        catch (error) {
            console.error('Error accessing media devices:', error);
            setIsConnected(false);
        }
    };
    const cleanupResources = () => {
        if (localStreamRef.current) {
            localStreamRef.current.getTracks().forEach(track => track.stop());
        }
        if (peerConnectionRef.current) {
            peerConnectionRef.current.close();
        }
    };
    const toggleMic = () => {
        if (localStreamRef.current) {
            const audioTrack = localStreamRef.current.getAudioTracks()[0];
            if (audioTrack) {
                audioTrack.enabled = !audioTrack.enabled;
                setIsMicOn(audioTrack.enabled);
            }
        }
    };
    const toggleCam = () => {
        if (localStreamRef.current) {
            const videoTrack = localStreamRef.current.getVideoTracks()[0];
            if (videoTrack) {
                videoTrack.enabled = !videoTrack.enabled;
                setIsCamOn(videoTrack.enabled);
            }
        }
    };
    const toggleScreenShare = async () => {
        try {
            if (!isScreenSharing) {
                const screenStream = await navigator.mediaDevices.getDisplayMedia({
                    video: true
                });
                const videoTrack = screenStream.getVideoTracks()[0];
                if (peerConnectionRef.current) {
                    const sender = peerConnectionRef.current.getSenders().find(s => s.track?.kind === 'video');
                    if (sender) {
                        sender.replaceTrack(videoTrack);
                    }
                }
                setIsScreenSharing(true);
                videoTrack.onended = () => {
                    setIsScreenSharing(false);
                };
            }
            else {
                const videoTrack = localStreamRef.current?.getVideoTracks()[0];
                if (peerConnectionRef.current && videoTrack) {
                    const sender = peerConnectionRef.current.getSenders().find(s => s.track?.kind === 'video');
                    if (sender) {
                        sender.replaceTrack(videoTrack);
                    }
                }
                setIsScreenSharing(false);
            }
        }
        catch (error) {
            console.error('Error sharing screen:', error);
        }
    };
    // Nút "Chia sẻ" trước đây là nút chết. Dùng Web Share API khi trình duyệt hỗ
    // trợ, nếu không thì copy liên kết; đều phản hồi rõ cho người dùng.
    const shareCall = async () => {
        const url = typeof window === "undefined" ? "" : window.location.href;
        try {
            if (typeof navigator !== "undefined" && navigator.share) {
                await navigator.share({ title: "Buổi tư vấn EduMap", url });
                return;
            }
            await navigator.clipboard.writeText(url);
            toast.success("Đã sao chép liên kết cuộc gọi.");
        }
        catch {
            // Người dùng huỷ hộp chia sẻ cũng vào đây — không cần báo lỗi.
        }
    };
    const endCall = () => {
        cleanupResources();
        setIsConnected(false);
        setCallDuration(0);
        window.history.back();
    };
    const formatDuration = (seconds: number) => {
        const hrs = Math.floor(seconds / 3600);
        const mins = Math.floor((seconds % 3600) / 60);
        const secs = seconds % 60;
        return `${hrs.toString().padStart(2, '0')}:${mins.toString().padStart(2, '0')}:${secs.toString().padStart(2, '0')}`;
    };
    const sendMessage = () => {
        if (newMessage.trim()) {
            setChatMessages(prev => [...prev, { sender: 'Bạn', message: newMessage }]);
            setNewMessage('');
        }
    };
    return (<div className="h-screen bg-background flex flex-col overflow-hidden">
      
      <div className="flex-1 p-6 relative flex gap-4">
        
        <div className="flex-1 bg-background rounded-xl overflow-hidden relative border border-border ">
          <div className="absolute inset-0 bg-card"/>

          {isConnected ? (<video ref={remoteVideoRef} autoPlay playsInline className="w-full h-full object-cover"/>) : (<div className="absolute inset-0 flex items-center justify-center">
              <div className="text-center">
                <div className="w-24 h-24 rounded-full bg-secondary border border-border flex items-center justify-center mb-4 mx-auto">
                  <Users className="w-10 h-10 text-foreground/70"/>
                </div>
                <p className="text-xl font-bold text-foreground/80">Mentor: Nguyễn Văn A</p>
                <p className="text-sm text-muted-foreground/60 mt-1">Đang chờ kết nối...</p>
              </div>
            </div>)}

          <div className="absolute bottom-6 left-6 p-3 rounded-xl bg-card/40 border border-border flex items-center gap-2">
            <div className={`w-2 h-2 rounded-full ${isConnected ? 'bg-success' : 'bg-destructive animate-pulse'}`}/>
            <span className="text-xs font-medium text-foreground/80">{formatDuration(callDuration)}</span>
          </div>

          <div className="absolute top-6 left-6 p-3 rounded-xl bg-card/40 border border-border">
            <p className="text-xs font-medium text-foreground/80">Mentor Session: AI Career Roadmaps</p>
          </div>
        </div>

        
        <div className="w-72 bg-card rounded-xl overflow-hidden relative border border-border  self-end mb-4 mr-4">
          {isCamOn ? (<video ref={localVideoRef} autoPlay playsInline muted className="w-full aspect-video object-cover"/>) : (<div className="w-full aspect-video flex items-center justify-center bg-card/40">
              <VideoOff className="w-8 h-8 text-muted-foreground/20"/>
            </div>)}
          <div className="absolute top-3 right-3 p-1.5 rounded-lg bg-card/40">
            <Maximize2 className="w-3 h-3 text-muted-foreground/60"/>
          </div>
          <div className="absolute bottom-3 left-3 p-1.5 rounded-lg bg-card/40">
            <span className="text-[10px] text-muted-foreground/60">Bạn</span>
          </div>
        </div>

        
        {showChat && (<div className="w-80 bg-background rounded-xl border border-border flex flex-col">
            <div className="p-4 border-b border-border">
              <p className="text-sm font-medium text-foreground/80">Chat</p>
            </div>
            <div className="flex-1 overflow-y-auto p-4 space-y-3">
              {chatMessages.map((msg, idx) => (<div key={idx} className={`flex flex-col ${msg.sender === 'Bạn' ? 'items-end' : 'items-start'}`}>
                  <span className="text-[10px] text-muted-foreground/60 mb-1">{msg.sender}</span>
                  <div className={`p-2 rounded-xl max-w-[80%] ${msg.sender === 'Bạn' ? 'bg-secondary text-foreground' : 'bg-card/20 text-foreground/80'}`}>
                    <p className="text-xs">{msg.message}</p>
                  </div>
                </div>))}
            </div>
            <div className="p-4 border-t border-border">
              <div className="flex gap-2">
                <input type="text" value={newMessage} onChange={(e) => setNewMessage(e.target.value)} onKeyPress={(e) => e.key === 'Enter' && sendMessage()} placeholder="Nhập tin nhắn..." className="flex-1 bg-card/20 border border-border rounded-xl px-3 py-2 text-xs text-foreground placeholder-white/40 focus:outline-none focus:border-foreground/30"/>
                <button onClick={sendMessage} className="p-2 rounded-xl bg-secondary text-foreground/70 hover:bg-muted">
                  <MessageCircle className="w-4 h-4"/>
                </button>
              </div>
            </div>
          </div>)}
      </div>

      
      <div className="h-28 bg-card border-t border-border px-12 flex items-center justify-between">
        <div className="flex items-center gap-4">
          <div className="p-3 rounded-lg bg-card border border-border">
            <p className="text-xs font-bold text-foreground/80">Session: AI Career Roadmaps</p>
            <p className="text-[10px] text-muted-foreground/60">Mentor-to-Student Call</p>
          </div>
        </div>

        <div className="flex items-center gap-4">
          <button onClick={toggleMic} className={`p-4 rounded-lg border transition-all ${isMicOn ? 'bg-card border-border text-foreground hover:bg-card' : 'bg-destructive/20 border-destructive/30 text-destructive'}`}>
            {isMicOn ? <Mic className="w-6 h-6"/> : <MicOff className="w-6 h-6"/>}
          </button>

          <button onClick={toggleCam} className={`p-4 rounded-lg border transition-all ${isCamOn ? 'bg-card border-border text-foreground hover:bg-card' : 'bg-destructive/20 border-destructive/30 text-destructive'}`}>
            {isCamOn ? <Video className="w-6 h-6"/> : <VideoOff className="w-6 h-6"/>}
          </button>

          <button onClick={toggleScreenShare} className={`p-4 rounded-lg border transition-all ${isScreenSharing ? 'bg-secondary border-foreground/30 text-foreground' : 'bg-card border-border text-foreground hover:bg-card'}`}>
            {isScreenSharing ? <MonitorOff className="w-6 h-6"/> : <Monitor className="w-6 h-6"/>}
          </button>

          <button onClick={() => setShowChat(!showChat)} aria-label="Bật/tắt trò chuyện" aria-pressed={showChat} className={`p-4 rounded-lg border transition-all ${showChat ? 'bg-secondary border-foreground/30 text-foreground' : 'bg-card border-border text-foreground hover:bg-card'}`}>
            <MessageCircle className="w-6 h-6"/>
          </button>

          <button onClick={shareCall} aria-label="Chia sẻ liên kết cuộc gọi" title="Chia sẻ liên kết" className="p-4 rounded-lg bg-card border border-border text-foreground hover:bg-muted transition-all">
            <Share2 className="w-6 h-6"/>
          </button>

          <button onClick={endCall} aria-label="Kết thúc cuộc gọi" className="mx-4 p-5 rounded-xl bg-destructive hover:bg-destructive text-destructive-foreground shadow-lg shadow-destructive/20 transition-all">
            <PhoneOff className="w-8 h-8"/>
          </button>
        </div>

        <div className="flex items-center gap-4">
          <button onClick={() => setShowChat(!showChat)} aria-label="Bảng trò chuyện và tuỳ chọn" title="Trò chuyện & tuỳ chọn" aria-pressed={showChat} className="p-4 rounded-lg bg-card border border-border text-muted-foreground hover:text-foreground transition-all">
            <Settings className="w-6 h-6"/>
          </button>
        </div>
      </div>
    </div>);
}
