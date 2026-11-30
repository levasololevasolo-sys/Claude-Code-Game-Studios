/* QA reachability: hero jump physics on a graph level grid (tools/qa/reach.py).
 * Reads: cols rows, then rows lines of the grid, from stdin.
 * Writes one line per standing node "x y" then edges "E x0 y0 x1 y1 kind".
 * Physics = src/player/player.gd with tuning.json numbers passed on argv:
 * run_speed gravity jump_speed max_fall jump_cut air_jump_mult dash_speed dash_time accel_air bog_jump_cells
 * Hero box 28x64, feet at (x, y). Cell 40 px. Solid: # S X. One-way: = B. Thorns ^ = fail. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
static int C, R; static char **G;
static double RUN, GRAV, JUMP, MAXF, JCUT, AJM, DSP, DT_, AACC, BOGJ;
static const double CELL = 40.0, HW = 14.0, HH = 64.0, DT = 1.0/60.0;
static char at(int x, int y){ if(x<0||y<0||x>=C||y>=R) return '#'; return G[y][x]; }
static int solid(int x,int y){ char c=at(x,y); return c=='#'||c=='S'||c=='X'; }
static int oneway(int x,int y){ char c=at(x,y); return c=='='||c=='B'||c=='r'; }
static int floorc(int x,int y){ return solid(x,y)||oneway(x,y); }
static int box_solid(double x,double y){ /* any solid cell overlapping box */
  int x0=(int)floor((x-HW+0.01)/CELL), x1=(int)floor((x+HW-0.01)/CELL);
  int y0=(int)floor((y-HH+0.01)/CELL), y1=(int)floor((y-0.01)/CELL);
  for(int yy=y0;yy<=y1;yy++) for(int xx=x0;xx<=x1;xx++) if(solid(xx,yy)) return 1; return 0; }
static int box_has(double x,double y,char ch){
  int x0=(int)floor((x-HW+0.01)/CELL), x1=(int)floor((x+HW-0.01)/CELL);
  int y0=(int)floor((y-HH+0.01)/CELL), y1=(int)floor((y-0.01)/CELL);
  for(int yy=y0;yy<=y1;yy++) for(int xx=x0;xx<=x1;xx++) if(at(xx,yy)==ch) return 1; return 0; }
static int stand(int cx,int fy){ /* node: feet on top of cell (cx,fy) */
  if(!floorc(cx,fy)) return 0; if(solid(cx,fy-1)||solid(cx,fy-2)) return 0;
  if(oneway(cx,fy-1)) return 0; if(at(cx,fy-1)=='^'||at(cx,fy-1)=='f') return 0; /* thorns, Smorodina fire: the hero is put back on his last ledge */ return 1; }
/* simulate; returns landing node in *lx,*ly or 0 on fail */
static int sim(double x,double y,double vx0,int dir,double hold,double dj,double dash,int drop,int *lx,int *ly){
  double vx=vx0, vy=0; int bog = at((int)floor(x/CELL),(int)floor((y-4)/CELL))=='~';
  if(!drop){ vy=-JUMP; if(bog){ double b=sqrt(2*GRAV*BOGJ*CELL+1); if(b<JUMP) vy=-b; } }
  int ajumps = bog?0:1; double t=0, dasht=-1; int dashed=0, dropframes = drop? (int)(0.22/DT):0;
  if(hold<0){ vy=0; } /* walk off */
  for(int i=0;i<240;i++){ t+=DT;
    if(dash>=0 && !dashed && t>=dash && dir!=0){ dashed=1; dasht=DT_; }
    if(dasht>0){ dasht-=DT; vx=dir*DSP; vy=0; if(dasht<=0) vx=dir*RUN; }
    else { double target=dir*RUN; double k=DT*AACC; if(k>1)k=1; vx+=(target-vx)*k;
      double g=GRAV; if(t>hold && vy<0) g*=JCUT; vy+=g*DT; if(vy>MAXF) vy=MAXF;
      if(dj>=0 && ajumps>0 && t>=dj){ vy=-JUMP*AJM; ajumps=0; } }
    /* x move */
    double nx=x+vx*DT; if(box_solid(nx,y)){ /* slide to wall */ nx=x; vx=0; } x=nx;
    double ny=y+vy*DT;
    if(vy<0){ if(box_solid(x,ny)){ ny=floor((ny-HH)/CELL+1)*CELL+HH; if(box_solid(x,ny)) ny=y; vy=0; } }
    else {
      /* landing: check cells crossed by feet */
      int fy0=(int)floor((y-0.01)/CELL)+1, fy1=(int)floor(ny/CELL);
      int x0=(int)floor((x-HW+0.01)/CELL), x1=(int)floor((x+HW-0.01)/CELL);
      for(int fy=fy0; fy<=fy1; fy++){ int hit=0;
        for(int xx=x0;xx<=x1;xx++){ if(solid(xx,fy)) hit=1; else if(oneway(xx,fy) && dropframes<=0) hit=1; }
        if(hit){ y=fy*CELL; int cx=(int)floor(x/CELL);
          if(!stand(cx,fy)){ /* standing on an edge cell: pick the supporting one */
            if(stand(x0,fy)&&floorc(x0,fy)) cx=x0; else if(stand(x1,fy)) cx=x1; }
          if(box_has(x,y,'^')) return 0;
          *lx=cx; *ly=fy; return stand(cx,fy); } }
      if(box_solid(x,ny)) { return 0; }
    }
    y=ny; if(dropframes>0) dropframes--;
    if(box_has(x,y,'^')) return 0;
    if(y>R*CELL+200) return 0;
  }
  return 0; }
int main(int argc,char**argv){
  if(argc<11){ fprintf(stderr,"args\n"); return 2; }
  RUN=atof(argv[1]);GRAV=atof(argv[2]);JUMP=atof(argv[3]);MAXF=atof(argv[4]);JCUT=atof(argv[5]);AJM=atof(argv[6]);DSP=atof(argv[7]);DT_=atof(argv[8]);AACC=atof(argv[9]);BOGJ=atof(argv[10]);
  int dj_on = argc>11 ? atoi(argv[11]) : 1;
  if(scanf("%d %d",&C,&R)!=2) return 2; G=malloc(sizeof(char*)*R);
  for(int y=0;y<R;y++){ G[y]=malloc(C+2); if(scanf("%s",G[y])!=1) return 2; }
  double holds[]={9,0.12}; double djs[]={-1,0.18,0.32,0.46}; double dashes[]={-1,0.12,0.5};
  for(int fy=1;fy<R;fy++) for(int cx=0;cx<C;cx++){ if(!stand(cx,fy)) continue;
    printf("N %d %d\n",cx,fy);
    double x=(cx+0.5)*CELL, y=fy*CELL; int lx,ly;
    /* walk to neighbours */
    for(int d=-1;d<=1;d+=2){ if(stand(cx+d,fy) && !solid(cx+d,fy-1) && !solid(cx+d,fy-2) && at(cx+d,fy-1)!='^') printf("E %d %d %d %d w %d 0 -1 -1\n",cx,fy,cx+d,fy,d); }
    for(int run=0;run<2;run++) for(int d=-1;d<=1;d++) for(int h=0;h<2;h++) for(int j=0;j<(dj_on?4:1);j++) for(int s=0;s<3;s++){
      if(d==0 && (s>0||run)) continue;
      if(run && !(stand(cx-d,fy)&&stand(cx-2*d,fy)&&!solid(cx-d,fy-1)&&!solid(cx-2*d,fy-1))) continue;
      double vx0 = run? d*RUN : 0;
      if(sim(x,y,vx0,d,holds[h],djs[j],dashes[s],0,&lx,&ly) && (lx!=cx||ly!=fy)) printf("E %d %d %d %d %s %d %.2f %.2f %.2f\n",cx,fy,lx,ly,run?"r":"j",d,holds[h],djs[j],dashes[s]); }
    /* walk off the edge (start at the edge with running speed) */
    for(int d=-1;d<=1;d+=2){ if(floorc(cx+d,fy)) continue; double ex=(cx+0.5)*CELL+d*(CELL*0.5+HW+1);
      for(int j=0;j<(dj_on?4:1);j++) for(int s=0;s<3;s++) if(sim(ex,y,d*RUN,d,-1,djs[j]-0.0,dashes[s],0,&lx,&ly) && (lx!=cx||ly!=fy)) printf("E %d %d %d %d f %d -1 %.2f %.2f\n",cx,fy,lx,ly,d,djs[j],dashes[s]);
      for(int s=0;s<1;s++) if(sim(ex,y,d*RUN,0,-1,-1,-1,0,&lx,&ly)&&(lx!=cx||ly!=fy)) printf("E %d %d %d %d f0 %d -1 -1 -1\n",cx,fy,lx,ly,d); }
    /* drop through a one-way floor */
    if(oneway(cx,fy)) for(int d=-1;d<=1;d++) if(sim(x,y+1,0,d,-1,-1,-1,1,&lx,&ly)&&(lx!=cx||ly!=fy)) printf("E %d %d %d %d d %d -1 -1 -1\n",cx,fy,lx,ly,d);
  }
  return 0; }
