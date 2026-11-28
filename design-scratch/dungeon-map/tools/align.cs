// Alignment check: how far a generated map is shifted from its input.
// Both pictures are scaled to 751x501 (half of 1503x1002), their edges are compared, and the
// x/y shift with the best edge correlation is reported (x2 for full-size pixels).
// A good output has best shift 0,0. dm1-dark-1 came out at dy=-4 (about 8 px), which is a reject.
// PowerShell:
//   Add-Type -Path align.cs -ReferencedAssemblies System.Drawing
//   [Align]::Best("DM1.jpg", "dm1-dark-2.png")
using System; using System.Drawing; using System.Drawing.Imaging;
public static class Align {
 static float[,] L(Bitmap b){var r=new float[b.Height,b.Width];var d=b.LockBits(new Rectangle(0,0,b.Width,b.Height),ImageLockMode.ReadOnly,PixelFormat.Format32bppArgb);var p=new byte[d.Stride*b.Height];System.Runtime.InteropServices.Marshal.Copy(d.Scan0,p,0,p.Length);b.UnlockBits(d);
  for(int y=0;y<b.Height;y++)for(int x=0;x<b.Width;x++){int i=y*d.Stride+x*4;r[y,x]=0.3f*p[i+2]+0.59f*p[i+1]+0.11f*p[i];}return r;}
 static float[,] G(float[,] a){int h=a.GetLength(0),w=a.GetLength(1);var g=new float[h,w];for(int y=1;y<h-1;y++)for(int x=1;x<w-1;x++){float gx=a[y,x+1]-a[y,x-1],gy=a[y+1,x]-a[y-1,x];g[y,x]=(float)Math.Sqrt(gx*gx+gy*gy);}return g;}
 public static string Best(string input,string output){var A=new Bitmap(Image.FromFile(input),751,501);var B=new Bitmap(Image.FromFile(output),751,501);var ga=G(L(A));var gb=G(L(B));double best=-1;int bx=0,by=0;double c0=0;
  for(int dy=-10;dy<=10;dy++)for(int dx=-10;dx<=10;dx++){double s=0,na=0,nb=0;for(int y=20;y<480;y+=2)for(int x=20;x<730;x+=2){double u=ga[y,x],v=gb[y+dy,x+dx];s+=u*v;na+=u*u;nb+=v*v;}double c=s/Math.Sqrt(na*nb);if(dx==0&&dy==0)c0=c;if(c>best){best=c;bx=dx;by=dy;}}
  return string.Format("best shift dx={0} dy={1} (x2 at full size) corr={2:F3} corr@0={3:F3}",bx,by,best,c0);}
}
