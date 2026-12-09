"use client";
import React, { useEffect, useState } from 'react';
import { avatarFallback, onImageError } from '@/src/lib/illustrations';
import { MessageSquare, Heart, Share2, ArrowLeft, Send, AlertTriangle, Clock, User, Loader2 } from 'lucide-react';
import Link from 'next/link';
import { communityService, Post, Comment } from '../../../../src/services/community.service';
import { authService } from '../../../../src/services/auth.service';
import { toast } from "@/src/lib/toast";
import { shareLink } from "@/src/lib/share";
import { BookmarkButton } from '@/components/ui/BookmarkButton';
export default function PostDetailPage({ params }: {
    params: {
        id: string;
    };
}) {
    const postId = params.id;
    const currentUser = authService.getUser();
    const [post, setPost] = useState<Post | null>(null);
    const [comments, setComments] = useState<Comment[]>([]);
    const [loading, setLoading] = useState(true);
    const [newComment, setNewComment] = useState('');
    const [submitting, setSubmitting] = useState(false);
    // Backend chưa có bảng `post_likes` (mỗi request +1) → chặn like lặp.
    // Trạng thái like thật từ API (`liked` / `is_liked`) thay vì đoán theo phiên.
    const [liked, setLiked] = useState(false);
    useEffect(() => {
        if (postId) {
            fetchPostAndComments();
        }
    }, [postId]);
    const fetchPostAndComments = async () => {
        try {
            setLoading(true);
            const [postData, commentsData] = await Promise.all([
                communityService.getPostById(postId),
                communityService.getComments(postId)
            ]);
            setPost(postData);
            setLiked(Boolean((postData as any)?.is_liked ?? (postData as any)?.liked));
            setComments(commentsData.comments || []);
        }
        catch (error: any) {
            toast.error('Không thể tải bài viết');
        }
        finally {
            setLoading(false);
        }
    };
    const handleLike = async () => {
        if (!authService.isLoggedIn()) {
            toast.error('Vui lòng đăng nhập để thích');
            return;
        }
        // Like ↔ bỏ thích thật: backend ghi/xoá `post_likes` và trigger cập nhật
        // `posts.like_count`, nên bấm lại là bỏ thích (trước đây chỉ cộng dồn).
        const wasLiked = liked;
        setLiked(!wasLiked);
        setPost((prev) => (prev ? { ...prev, like_count: Math.max(0, Number(prev.like_count || 0) + (wasLiked ? -1 : 1)) } : prev));
        try {
            const result = wasLiked
                ? await communityService.unlikePost(postId)
                : await communityService.likePost(postId);
            const payload = result?.data ?? result;
            if (typeof payload?.like_count === "number") {
                const count = payload.like_count;
                setPost((prev) => (prev ? { ...prev, like_count: count } : prev));
            }
        }
        catch (error) {
            // Hoàn tác khi server từ chối.
            setLiked(wasLiked);
            setPost((prev) => (prev ? { ...prev, like_count: Math.max(0, Number(prev.like_count || 0) + (wasLiked ? 1 : -1)) } : prev));
            toast.error(wasLiked ? 'Không thể bỏ thích bài viết' : 'Không thể thích bài viết');
        }
    };
    const handleComment = async (e: React.FormEvent) => {
        e.preventDefault();
        if (!authService.isLoggedIn()) {
            toast.error('Vui lòng đăng nhập để bình luận');
            return;
        }
        if (!newComment.trim())
            return;
        try {
            setSubmitting(true);
            const res = await communityService.addComment(postId, newComment);
            const created = res?.comment ?? res;
            if (res?.moderation_message) {
                toast.info(res.moderation_message, { duration: 5000 });
            }
            else if (created?.id) {
                toast.success('Đã gửi bình luận');
                setComments([...comments, created]);
                if (post)
                    setPost({ ...post, comment_count: Number(post.comment_count) + 1 });
            }
            else {
                toast.success('Đã gửi bình luận');
                await fetchPostAndComments();
            }
            setNewComment('');
        }
        catch (error: any) {
            toast.error(error.message || 'Lỗi khi gửi bình luận');
        }
        finally {
            setSubmitting(false);
        }
    };
    if (loading) {
        return (<div className="min-h-dvh bg-background flex items-center justify-center">
        <Loader2 className="w-10 h-10 text-muted-foreground animate-spin"/>
      </div>);
    }
    if (!post) {
        return (<div className="min-h-dvh bg-background text-foreground flex flex-col items-center justify-center">
              <h1 className="text-2xl font-bold mb-4">Không tìm thấy bài viết</h1>
              <Link href="/community" className="text-foreground/70 hover:text-foreground hover:underline">Quay lại Cộng đồng</Link>
          </div>);
    }
    return (<div className="min-h-dvh bg-background text-foreground p-4 md:p-8">
      <div className="max-w-3xl mx-auto space-y-6">

        <Link href="/community" className="flex items-center gap-2 text-muted-foreground/60 hover:text-foreground transition-colors text-sm font-bold w-fit">
          <ArrowLeft className="w-4 h-4"/> QUAY LẠI
        </Link>

        <article className="bg-card border border-border rounded-xl p-6 md:p-8">
            <div className="flex items-center justify-between mb-6">
                <div className="flex items-center gap-4">
                    <img src={post.author?.avatar_url || avatarFallback(post.author?.full_name)} onError={onImageError(avatarFallback(post.author?.full_name))} alt="" className="w-12 h-12 rounded-full bg-card"/>
                    <div>
                        <h4 className="font-bold text-muted-foreground/70">{post.author?.full_name}</h4>
                        <p className="text-xs text-muted-foreground flex items-center gap-2">
                            <Clock className="w-3 h-3"/> {new Date(post.created_at).toLocaleString('vi-VN')}
                            {post.group && <span className="bg-card/20 px-2 py-0.5 rounded text-foreground/70 border border-border">{post.group.name}</span>}
                        </p>
                    </div>
                </div>
                <BookmarkButton targetType="community_post" targetId={post.id} size="sm"/>
            </div>

            <div className="space-y-4">
                <h1 className="text-2xl md:text-3xl font-semibold text-foreground leading-snug">{post.title}</h1>
                <div className="text-muted-foreground/60 text-base leading-relaxed whitespace-pre-wrap">
                    {post.content}
                </div>
            </div>

            <div className="mt-8 pt-4 border-t border-border flex items-center gap-6">
                <button onClick={handleLike} aria-pressed={liked} aria-label={liked ? "Bỏ thích bài viết" : "Thích bài viết"} className={`group flex items-center gap-2 font-bold transition-colors ${liked ? "text-primary" : "text-muted-foreground/60 hover:text-primary"}`}>
                    <Heart size={20} className={`transition-transform group-active:scale-75 ${liked ? "fill-current" : ""}`}/>
                    {post.like_count ?? 0}
                </button>
                <div className="flex items-center gap-2 text-muted-foreground/60 font-bold">
                    <MessageSquare size={20}/>
                    {post.comment_count}
                </div>
                <button type="button" onClick={() => shareLink({ title: post.title, text: `${post.title} — Cộng đồng EduMap`, url: `${typeof window !== "undefined" ? window.location.origin : ""}/community/post/${post.id}` })} aria-label={`Chia sẻ bài viết ${post.title}`} className="flex items-center gap-2 text-muted-foreground/60 hover:text-foreground transition-colors font-bold ml-auto">
                    <Share2 size={20}/>
                </button>
            </div>
        </article>

        <div className="bg-card/50 border border-border rounded-xl p-6 md:p-8 space-y-8">
            <h3 className="text-xl font-bold flex items-center gap-2">
                <MessageSquare className="w-5 h-5 text-muted-foreground"/> Bình luận ({comments.length})
            </h3>

            <form onSubmit={handleComment} className="flex gap-4">
                <div className="w-10 h-10 rounded-full bg-card shrink-0 flex items-center justify-center border border-border overflow-hidden">
                    {authService.isLoggedIn() ? (<img src={currentUser?.avatar_url || avatarFallback(currentUser?.fullName)} onError={onImageError(avatarFallback(currentUser?.fullName))} alt="" className="w-full h-full object-cover"/>) : (<User className="w-5 h-5 text-muted-foreground"/>)}
                </div>
                <div className="flex-1 space-y-3">
                    <textarea rows={3} value={newComment} onChange={e => setNewComment(e.target.value)} placeholder={authService.isLoggedIn() ? "Viết bình luận của bạn..." : "Vui lòng đăng nhập để bình luận"} disabled={!authService.isLoggedIn()} className="w-full bg-card/40 border border-border rounded-lg p-4 text-sm outline-none focus:border-primary transition-colors resize-none disabled:opacity-50"/>
                    <div className="flex justify-between items-center">
                        <span className="text-[10px] text-muted-foreground flex items-center gap-1">
                            <AlertTriangle className="w-3 h-3"/> AI sẽ kiểm duyệt nội dung
                        </span>
                        <button type="submit" disabled={!authService.isLoggedIn() || submitting || !newComment.trim()} className="bg-primary hover:bg-primary/90 text-primary-foreground font-bold py-2 px-6 rounded-xl transition-all disabled:opacity-50 flex items-center gap-2">
                            {submitting ? <Loader2 className="w-4 h-4 animate-spin"/> : <Send className="w-4 h-4"/>} Gửi
                        </button>
                    </div>
                </div>
            </form>

            <div className="space-y-6 pt-6">
                {comments.length > 0 ? comments.map(comment => (<div key={comment.id} className="flex gap-4 group">
                        <img src={comment.author?.avatar_url || avatarFallback(comment.author?.full_name)} onError={onImageError(avatarFallback(comment.author?.full_name))} alt="" className="w-10 h-10 rounded-full bg-card shrink-0"/>
                        <div className="flex-1 space-y-1">
                            <div className="flex items-baseline gap-2">
                                <span className="font-bold text-sm text-muted-foreground/70">{comment.author?.full_name}</span>
                                <span className="text-[10px] text-muted-foreground">{new Date(comment.created_at).toLocaleString('vi-VN')}</span>
                            </div>
                            <div className="bg-card/40 border border-border rounded-lg rounded-tl-none p-4 text-sm text-muted-foreground/60">
                                {comment.content}
                            </div>
                        </div>
                    </div>)) : (<div className="text-center py-8 text-muted-foreground text-sm italic">
                        Chưa có bình luận nào. Hãy là người đầu tiên!
                    </div>)}
            </div>
        </div>

      </div>
    </div>);
}
