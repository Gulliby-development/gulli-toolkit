using System; using System.Drawing; using System.Drawing.Imaging; using System.Drawing.Drawing2D; using System.Collections.Generic;
public static class DimX {
 static byte[] Px(Bitmap b,out int s){var d=b.LockBits(new Rectangle(0,0,b.Width,b.Height),ImageLockMode.ReadOnly,PixelFormat.Format32bppArgb);s=d.Stride;var p=new byte[s*b.Height];System.Runtime.InteropServices.Marshal.Copy(d.Scan0,p,0,p.Length);b.UnlockBits(d);return p;}
 static float[] Box(float[] a,int w,int h,int r){var I=new double[(w+1)*(h+1)];for(int y=0;y<h;y++){double row=0;for(int x=0;x<w;x++){row+=a[y*w+x];I[(y+1)*(w+1)+x+1]=I[y*(w+1)+x+1]+row;}}
  var o=new float[w*h];for(int y=0;y<h;y++)for(int x=0;x<w;x++){int x0=Math.Max(0,x-r),x1=Math.Min(w,x+r+1),y0=Math.Max(0,y-r),y1=Math.Min(h,y+r+1);o[y*w+x]=(float)((I[y1*(w+1)+x1]-I[y0*(w+1)+x1]-I[y1*(w+1)+x0]+I[y0*(w+1)+x0])/((x1-x0)*(y1-y0)));}return o;}
 static void Save(byte[] buf,int w,int h,string f){var o=new Bitmap(w,h,PixelFormat.Format32bppArgb);var d=o.LockBits(new Rectangle(0,0,w,h),ImageLockMode.WriteOnly,PixelFormat.Format32bppArgb);System.Runtime.InteropServices.Marshal.Copy(buf,0,d.Scan0,buf.Length);o.UnlockBits(d);o.Save(f,ImageFormat.Png);o.Dispose();}
 // orig: unfilled light floor (mask source); dark: picture to dim; scroll: floor 1 keeps its title scroll
 // cw,ch: size of the corner boxes searched for gold ornaments; curlW,curlH: page curl box at top right
 public static void Run(string orig,string dark,bool scroll,double alpha,int cw,int ch,int curlW,int curlH,string outp,string maskp,bool frame=true){
  var ob=new Bitmap(orig);int w=ob.Width,h=ob.Height,s;var p=Px(ob,out s);
  var nd=new bool[w*h];for(int y=0;y<h;y++)for(int x=0;x<w;x++){int i=y*s+x*4;nd[y*w+x]=0.3*p[i+2]+0.59*p[i+1]+0.11*p[i]>=140;}
  var lab=new int[w*h];var sizes=new List<int>{0};int n=0;var st=new Stack<int>();
  for(int q0=0;q0<w*h;q0++){if(!nd[q0]||lab[q0]!=0)continue;n++;int c=0;lab[q0]=n;st.Push(q0);while(st.Count>0){int q=st.Pop();c++;int x=q%w,y=q/w;for(int dy=-1;dy<=1;dy++)for(int dx=-1;dx<=1;dx++){int nx=x+dx,ny=y+dy;if(nx<0||ny<0||nx>=w||ny>=h)continue;int r=ny*w+nx;if(nd[r]&&lab[r]==0){lab[r]=n;st.Push(r);}}}sizes.Add(c);}
  int bg=1;for(int k=1;k<=n;k++)if(sizes[k]>sizes[bg])bg=k;
  var m=new bool[w*h];for(int k=0;k<w*h;k++)m[k]=lab[k]!=bg;
  var l2=new int[w*h];var sz=new List<int[]>();n=0;
  for(int q0=0;q0<w*h;q0++){if(!m[q0]||l2[q0]!=0)continue;n++;int c=0;l2[q0]=n;st.Push(q0);while(st.Count>0){int q=st.Pop();c++;int x=q%w,y=q/w;for(int dy=-1;dy<=1;dy++)for(int dx=-1;dx<=1;dx++){int nx=x+dx,ny=y+dy;if(nx<0||ny<0||nx>=w||ny>=h)continue;int r=ny*w+nx;if(m[r]&&l2[r]==0){l2[r]=n;st.Push(r);}}}sz.Add(new int[]{n,c});}
  sz.Sort((a,b2)=>b2[1].CompareTo(a[1]));
  var keepIds=new HashSet<int>();int nk=(scroll?3:2)-(frame?0:1);for(int k=0;k<nk;k++)keepIds.Add(sz[k][0]);
  var db=new Bitmap(w,h);using(var g=Graphics.FromImage(db)){g.InterpolationMode=InterpolationMode.HighQualityBicubic;var src=Image.FromFile(dark);g.DrawImage(src,0,0,w,h);src.Dispose();}
  var dp=Px(db,out s);
  var keep=new float[w*h];
  for(int y=0;y<h;y++)for(int x=0;x<w;x++){int i=y*w+x;int L=l2[i];
    if(keepIds.Contains(L)&&!(scroll&&L==sz[1][0]&&!(x<1072&&y<140)))keep[i]=1;
    if(!frame){continue;}
    if(x<34||y<30||x>=w-34||y>=h-30)keep[i]=1;          // torn edge band
    if(x>=w-curlW&&y<curlH)keep[i]=1;                   // page curl, top right
    int j=y*s+x*4;int B=dp[j],G=dp[j+1],R=dp[j+2];
    bool inCorner=(x<cw||x>=w-cw)&&(y<ch||y>=h-ch);
    if(inCorner&&R>150&&G>105&&R-B>110&&R+G+B>360)keep[i]=1;} // gold ornaments
  var k1=Box(keep,w,h,4);for(int i=0;i<w*h;i++)k1[i]=k1[i]>0.01f?1:0;var km=Box(Box(k1,w,h,4),w,h,4);
  var chans=new float[3][];for(int c=0;c<3;c++){chans[c]=new float[w*h];for(int i=0;i<w*h;i++)chans[c][i]=dp[(i/w)*s+(i%w)*4+c];}
  var bgc=new float[3][];for(int c=0;c<3;c++)bgc[c]=Box(Box(chans[c],w,h,20),w,h,20);
  int S=w*4;var op=new byte[S*h];var mp=new byte[S*h];
  for(int i=0;i<w*h;i++){double t=km[i]+(1-km[i])*alpha;int j=(i/w)*S+(i%w)*4;for(int c=0;c<3;c++){double v=bgc[c][i]+(chans[c][i]-bgc[c][i])*t;op[j+c]=(byte)Math.Max(0,Math.Min(255,Math.Round(v)));mp[j+c]=(byte)(km[i]*255);}op[j+3]=255;mp[j+3]=255;}
  Save(op,w,h,outp);Save(mp,w,h,maskp);}
}
